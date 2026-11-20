# ms12 como cliente de db04 (redis-cache)

18-nov-2026 · rama `feat/inf05/bases-datos/ms12-redis-cache`

## Qué cambió

Se agregó `ms12` a `redis_cache_clientes`. Desde ahora `ms12.datos.env` trae `REDIS_CACHE_URL`.

## Por qué

El chat entre el inversionista y su comisionista (escenario 6) consultaba ms12 cada 5 s. Ahora va en tiempo real con el mismo camino que los avisos de ms08:

1. ms12 guarda el mensaje en su base y lo publica en el canal `usuario.{id}` de db04 (Pub/Sub, efímero) del destinatario y del autor, con `tipo: chat.mensaje`.
2. ms13 lo reenvía tal cual por `/ws` a los sockets abiertos de cada uno.

No es un evento de negocio: el historial queda en la base de ms12 y no pasa por RabbitMQ. Se usa db04 (no db05) porque es efímero y es el canal `usuario.{id}` que ya escucha ms13.

## Cómo se aplica

Correr el playbook con el rol `bases_datos` (reescribe `ms12.datos.env`) y recrear ms12. Depende de la rama `feat/ms12/asesoria/chat-tiempo-real` de ms12; sin esta variable, ms12 sigue funcionando y el frontend se queda con la consulta periódica de respaldo.

## Verificación

`yamllint` y `ansible-lint`: ver el borrador del PR.
