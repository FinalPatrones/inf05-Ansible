# db06 Elasticsearch para la auditoría de ms09

10-nov-2026 · S5-03 (registro inmutable de eventos de negocio)

## Qué cambió

- Contenedor `acciones-ud-db06` en el compose de las bases: Elasticsearch 9.5.5, un nodo, volumen db12 `es_data`, puerto `127.0.0.1:9200`.
- `vm.max_map_count=262144` en el host (Elasticsearch no arranca sin él).
- Claves nuevas en Infisical `/bases-datos`: `ELASTIC_PASSWORD` (superusuario) y `ES_MS09`. Se generan solas en la primera ejecución.
- `elasticsearch_clientes` en `defaults/main.yml`: por cada servicio, un rol y un usuario de Elasticsearch (tareas en `elasticsearch.yml`).
- `ms09.datos.env` trae `ELASTICSEARCH_URL`, `ELASTICSEARCH_USER` y `ELASTICSEARCH_PASSWORD`.

## Por qué así

- **Heap de 256 MB y no 1 GB (catálogo).** La VPS tiene 3,8 GB y ya usa swap; db02 se descartó por lo mismo. Para el volumen del proyecto alcanza. Si db06 se queda corto, el síntoma es `CircuitBreakingException` en los logs de ms09-consumidor: subir `db06_heap` y `db06_memoria` juntos (el contenedor necesita ~2,5 × el heap).
- **Append-only también en la base.** El rol `ms09` solo tiene `create_doc` sobre `auditoria-*` (más `create_index`, `read`, `view_index_metadata` y `maintenance` para el refresh). Ni con un error en el código ms09 puede editar o borrar un registro; solo el superusuario `elastic` puede, y eso lo detecta la verificación de la cadena.
- **Sin TLS.** db06 solo se alcanza por la red `acciones-ud-datos` y por `127.0.0.1`, igual que las demás bases.

## Disco (db12)

Elasticsearch deja los índices en solo lectura al 95 % del disco. Si pasa, ms09 reencola los eventos (no se pierden mientras la cola `ms09.eventos` no se llene). Queda en el backlog una alerta de Grafana antes de llegar ahí.

## Cómo se aplica

Correr el workflow de Ansible con el rol `bases_datos`. Luego, en inf04, levantar `ms09` y `ms09-consumidor`.

## Verificación en la VPS

```bash
ssh -L 9200:127.0.0.1:9200 ubuntu@51.161.102.40
curl -u elastic:$ELASTIC_PASSWORD 'http://localhost:9200/_cluster/health?pretty'   # status: green
curl -u elastic:$ELASTIC_PASSWORD 'http://localhost:9200/_security/user/ms09?pretty'
```
