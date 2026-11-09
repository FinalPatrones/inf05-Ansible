#!/usr/bin/env bash
# Prueba de restauración de un respaldo de db16/db21 (AUD-184). Se corre en un equipo
# del equipo con Docker, NUNCA en la VPS: necesita la llave privada age.
#
#   Desde Azure (db21):
#     AZURE_BLOB_SAS_LECTURA='sp=r&...' scripts/verificar-respaldo.sh --llave ~/respaldos.key [AAAA-MM-DD]
#   Desde una carpeta ya descargada (p. ej. db16 copiada por scp):
#     scripts/verificar-respaldo.sh --llave ~/respaldos.key --dir ./2026-11-09
#
# Pasos: descarga → sha256 contra el manifiesto → descifra → restaura db01 en un
# postgres temporal y db03 en un mongo temporal → cuenta tablas, filas y documentos.
# Los contenedores temporales se borran al terminar.
#
# Variables: AZURE_BLOB_CUENTA (accionesudpatrones), AZURE_BLOB_CONTENEDOR (respaldos),
# AZURE_BLOB_SAS_LECTURA (SAS de solo Leer, de pocas horas), PG_IMAGEN, MONGO_IMAGEN.
set -euo pipefail

CUENTA=${AZURE_BLOB_CUENTA:-accionesudpatrones}
CONTENEDOR=${AZURE_BLOB_CONTENEDOR:-respaldos}
PG_IMAGEN=${PG_IMAGEN:-postgres:18-alpine}
MONGO_IMAGEN=${MONGO_IMAGEN:-mongo:7.0}
LLAVE='' DIR='' FECHA=''

uso() { sed -n '2,15p' "$0"; exit 2; }
while [ $# -gt 0 ]; do
  case $1 in
    --llave) LLAVE=$2; shift 2 ;;
    --dir) DIR=$2; shift 2 ;;
    -h|--help) uso ;;
    *) FECHA=$1; shift ;;
  esac
done
[ -n "$LLAVE" ] && [ -r "$LLAVE" ] || { echo "Falta --llave (llave privada age legible)" >&2; uso; }
for c in age docker sha256sum; do command -v "$c" >/dev/null || { echo "Falta el comando $c" >&2; exit 1; }; done

TRABAJO=$(mktemp -d)
SUF=$$
limpiar() { docker rm -f "verif-db01-$SUF" "verif-db03-$SUF" >/dev/null 2>&1 || true; rm -rf "$TRABAJO"; }
trap limpiar EXIT
paso() { printf '\n== %s\n' "$*"; }

# --- 1. Obtener los archivos ---------------------------------------------------------
if [ -n "$DIR" ]; then
  cp -r "$DIR"/. "$TRABAJO/"
  FECHA=${FECHA:-$(basename "$(cd "$DIR" && pwd)")}
else
  : "${AZURE_BLOB_SAS_LECTURA:?Falta AZURE_BLOB_SAS_LECTURA (SAS de solo lectura del contenedor)}"
  SAS=${AZURE_BLOB_SAS_LECTURA#\?}
  FECHA=${FECHA:-$(date +%F)}
  bajar() {
    mkdir -p "$(dirname "$TRABAJO/$1")"
    printf 'url = "https://%s.blob.core.windows.net/%s/%s/%s?%s"\n' "$CUENTA" "$CONTENEDOR" "$FECHA" "$1" "$SAS" |
      curl --silent --show-error --fail --retry 3 -K - -o "$TRABAJO/$1"
  }
  paso "Descargando $FECHA de $CUENTA/$CONTENEDOR"
  bajar manifiesto.sha256 || { echo "No hay manifiesto para $FECHA: el respaldo no existe o no terminó" >&2; exit 1; }
  while read -r _ archivo; do bajar "$archivo"; done <"$TRABAJO/manifiesto.sha256"
fi

# --- 2. Integridad ------------------------------------------------------------------
paso "Integridad (sha256 contra el manifiesto)"
( cd "$TRABAJO" && sha256sum --check --strict manifiesto.sha256 )

# --- 3. Descifrar --------------------------------------------------------------------
paso "Descifrando con age"
while IFS= read -r -d '' f; do age -d -i "$LLAVE" -o "${f%.age}" "$f" && rm "$f"; done \
  < <(find "$TRABAJO" -name '*.age' -print0)
( cd "$TRABAJO" && find . -type f -printf '  %P (%s bytes)\n' | sort )

# --- 4. db01 en un PostgreSQL temporal -----------------------------------------------
paso "Restaurando db01 en $PG_IMAGEN"
docker run -d --rm --name "verif-db01-$SUF" -e POSTGRES_PASSWORD=verificacion "$PG_IMAGEN" >/dev/null
until docker exec "verif-db01-$SUF" pg_isready -U postgres -q 2>/dev/null; do sleep 1; done
sleep 2
psql_v() { docker exec -i "verif-db01-$SUF" psql -U postgres -AtX "$@"; }
# Roles y contraseñas; "role postgres already exists" es esperado.
psql_v -q -f - <"$TRABAJO/db01/globales.sql" 2>&1 | grep -v 'already exists' || true

CONTEO="SELECT count(*), coalesce(sum((xpath('/row/c/text()', query_to_xml(format('SELECT count(*) AS c FROM %I.%I',
  table_schema, table_name), false, true, '')))[1]::text::bigint), 0)
  FROM information_schema.tables WHERE table_type = 'BASE TABLE' AND table_schema NOT IN ('pg_catalog', 'information_schema')"
printf '%-22s %8s %10s\n' BASE TABLAS FILAS
for dump in "$TRABAJO"/db01/*.dump; do
  base=$(basename "$dump" .dump)
  psql_v -q -c "CREATE DATABASE \"$base\""
  docker exec -i "verif-db01-$SUF" pg_restore -U postgres -d "$base" --exit-on-error <"$dump"
  IFS='|' read -r tablas filas < <(psql_v -d "$base" -c "$CONTEO")
  printf '%-22s %8s %10s\n' "$base" "$tablas" "$filas"
done

# --- 5. db03 en un MongoDB temporal --------------------------------------------------
paso "Restaurando db03 en $MONGO_IMAGEN"
docker run -d --rm --name "verif-db03-$SUF" "$MONGO_IMAGEN" >/dev/null
until docker exec "verif-db03-$SUF" mongosh --quiet --norc --eval 'db.adminCommand("ping").ok' >/dev/null 2>&1; do sleep 1; done
printf '%-22s %8s %10s\n' BASE COLECCIONES DOCUMENTOS
docker exec -i "verif-db03-$SUF" mongorestore --quiet --archive --gzip --drop --nsExclude 'admin.*' <"$TRABAJO/db03/db03.archive.gz"
docker exec "verif-db03-$SUF" mongosh --quiet --norc --eval '
  db.adminCommand({ listDatabases: 1 }).databases
    .filter(d => !["admin", "config", "local"].includes(d.name))
    .forEach(d => {
      const b = db.getSiblingDB(d.name);
      const cols = b.getCollectionNames();
      const docs = cols.reduce((n, c) => n + b.getCollection(c).countDocuments(), 0);
      print(d.name.padEnd(22) + String(cols.length).padStart(8) + String(docs).padStart(10));
    });'

paso "Respaldo $FECHA restaurado sin errores"
