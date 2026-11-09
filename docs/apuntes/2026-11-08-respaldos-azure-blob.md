# Respaldos db16 con copia en Azure Blob (db21) — 8 nov 2026

Tarea: **AUD-184** (S7-02, épica AUD-88 EP-01): "respaldos diarios en db16" y "probar la restauración de un respaldo, no solo crearlo".

## Decisiones

- **db21 = Azure Blob Storage** (cuenta `accionesudpatrones`, `eastus`, RA-GRS, nivel Hot), la "copia diaria fuera de la VPS" que el catálogo ya pedía para db16. Era el siguiente ID libre: db18–db20 los usa la observabilidad. Se paga con los créditos de Azure for Students; para el cliente debe cotizarse como respaldo externo con su costo real.
- **Cifrado con age antes de subir.** En la VPS solo está la llave **pública** (`AGE_DESTINATARIO`). La privada **no va a Infisical**: la identidad de máquina de la VPS lee el proyecto, así que quedaría legible desde la VPS. Se guarda en el equipo de quien restaura, en un gestor de contraseñas y en una copia offline. Si alguien toma la VPS, no puede leer respaldos viejos. Se descartó un KMS (Key Vault): Infisical ya es el gestor de secretos, y una llave borrada en Key Vault dejaría los respaldos ilegibles.
- **SAS por contenedor en vez de la clave de cuenta:** permisos Crear y Escribir, IP `51.161.102.40`, solo HTTPS y fecha de vencimiento. El SAS viaja a curl por la entrada estándar (`-K -`), no por argumentos, así que no aparece en `ps`.
- **Subida con curl (Put Blob) en vez de azcopy:** sin repositorio de Microsoft ni binario extra; los dumps son pequeños (Put Blob admite hasta 5000 MiB). `Content-MD5` hace que Azure rechace un archivo corrupto en el camino.
- **El manifiesto se sube de último:** si `AAAA-MM-DD/manifiesto.sha256` existe en Azure, el respaldo de ese día está completo.
- **Las bases de db01 se descubren en cada ejecución** (`pg_database`) en vez de leer `postgres_bases`. Así no depende de los defaults de `bases_datos` ni se queda atrás si se agrega un ms#.
- **Nunca sube en claro:** con Azure configurado pero sin llave age, el script falla.
- **Retención:** 7 días en la VPS (disco limitado); en Azure, con una regla de ciclo de vida del portal (Cool a los 7 días, borrar a los 60).
- Se agregó **shellcheck** al `make calidad` y a `calidad.yml` para los scripts nuevos.

## Verificación (8 nov, en local)

- `make calidad`: sintaxis, yamllint, ansible-lint (perfil production, 0 fallos), shellcheck y 69 pruebas. Las de respaldos usan dobles de docker, curl y age: modo solo local, subida cifrada y en orden, SAS fuera de los argumentos, retención, negativa a subir en claro, db01 sin bases y SAS mal pegado (URL completa).
- **De punta a punta con Docker real:** `postgres:18-alpine` con 2 bases y roles propios y `mongo:7.0` con 2 bases → `acciones-ud-respaldo` → `scripts/verificar-respaldo.sh --dir`. Las sumas sha256 coinciden y se restauraron bd_identidad (1 tabla, 250 filas), bd_ordenes (2 tablas, 40 filas), mdb_mercado (120 documentos) y mdb_notificaciones (3).
- **age real** (Alpine, en un contenedor desechable): la llave generada cifra y descifra correctamente.
- **Azure:** se creó el contenedor privado `respaldos` y un SAS `cw` restringido a la IP de la VPS, que vence el 31-dic-2026; todo se cargó en Infisical `prod` `/respaldos`.
- **No se probó todavía:** la subida real a Azure, porque el SAS solo sirve desde la IP de la VPS. Se prueba al aplicar (ver el PR).
