# 2026-11-02 · Secretos de ms03 (Alpaca Market Data) y prueba de integración

Rama: `fix/inf05/secretos/prueba-ms03-alpaca`.

## Qué pasó

- Se creó la carpeta `/ms03` en Infisical `prod` con cuatro variables:
  - `ALPACA_CLIENT_ID` y `ALPACA_CLIENT_SECRET` como **referencias** a `/ms05` (`${prod.ms05.ALPACA_CLIENT_ID}` y `${prod.ms05.ALPACA_CLIENT_SECRET}`);
  - `ALPACA_AUTH_URL=https://authx.sandbox.alpaca.markets`;
  - `ALPACA_DATA_URL=https://data.sandbox.alpaca.markets`.

  ms03 usa el cliente OAuth2 de la Broker API de ms05 (ver `ProyectoFinal/docs/apuntes/2026-11-02-ms03-credenciales-alpaca-market-data.md`). Con referencias, una rotación en `/ms05` llega sola a ms03.
- El rol `secretos_servicios` no necesita cambios: ya lee `/msNN` cuando existe.
- `GET /api/v4/secrets` **expande las referencias por defecto**, aunque no se le pase `expandSecretReferences=true`. Se verificó con y sin el parámetro: en los dos casos llegan 26 y 44 caracteres, no el texto `${…}`. Así, `ms03.env` en la VPS tendrá los valores reales.

## Corrección

`tests/integracion_infisical.yml` exigía `prueba_claves.ms03 == ['SECRET_APP']`. Esa aserción **ya fallaba en `main`**: desde que existen `DOMINIO_PUBLICO` y `DOCS_OCULTAR_EN_IP` en `/compartidos`, ms03 recibe tres variables. Ahora comprueba que estén las cuatro de Alpaca, igual que se hace con ms05 y ms08, sin exigir la lista exacta.

## Verificación

En un contenedor `python:3.12-slim`, con ansible-core y la sesión del CLI de Infisical (`INFISICAL_TOKEN`):

- sintaxis de los tres playbooks, `yamllint --strict` y `ansible-lint` (perfil *production*) sin hallazgos;
- `tests/unitarias.yml`: ok=33, failed=0;
- `tests/integracion_infisical.yml` contra Infisical real: ok=21, failed=0. ms03 recibe `ALPACA_AUTH_URL`, `ALPACA_CLIENT_ID`, `ALPACA_CLIENT_SECRET`, `ALPACA_DATA_URL`, `DOCS_OCULTAR_EN_IP`, `DOMINIO_PUBLICO` y `SECRET_APP`;
- con `infisical run --path /ms03`, el token OAuth2 se emite y `GET /v2/stocks/snapshots` responde 200.

Las pruebas corren como root dentro del contenedor (`USER=root`): la tarea que crea la carpeta temporal hace `chown` al `$USER`, que no existe en una imagen sin ese usuario. En la VPS y en el CI no aplica.
