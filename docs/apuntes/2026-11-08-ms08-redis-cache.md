# ms08 como cliente de db04 (redis-cache)

8-nov-2026 · rama `feat/inf05/bases-datos/ms08-redis-cache`

## Qué cambió

Se agregó `ms08` a `redis_cache_clientes`. Desde ahora `ms08.datos.env` trae `REDIS_CACHE_URL`.

## Por qué

El frontend avisa con un toast en tiempo real cuando hay una notificación nueva. La entrega va así:

1. ms08 publica la notificación en el canal `usuario.{id}` de db04 (Pub/Sub, efímero).
2. ms13 la reenvía por `/ws` a los sockets abiertos del usuario.

ms08 sigue sin publicar eventos en RabbitMQ: el aviso en vivo no es un hecho de negocio y el historial ya queda en db03.

## Cómo se aplica

Correr el playbook con el rol `bases_datos` (reescribe `ms08.datos.env`) y recrear ms08.

## Verificación

`ansible-lint` y `yamllint`: ver el borrador del PR.
