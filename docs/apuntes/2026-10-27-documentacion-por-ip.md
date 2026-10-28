# 27-oct-2026 · Server de la IP pública para la documentación OpenAPI

Rama: `feat/inf05/nginx/documentacion-por-ip` (desde `main`, `d79212d`). Convención nueva en `repositorios/CLAUDE.md` §10. Va con inf04 `feat/inf04/inf01/documentacion-por-ip` (el snippet) y ms01 (springdoc).

## Decisión

La documentación OpenAPI de los ms# (`snippets/acciones-ud-docs.conf`, lo instala inf04) se publica **solo por la IP pública, nunca por el dominio**. Una variable nueva de Infisical `prod` `/compartidos` la puede apagar:

| `DOCS_OCULTAR_EN_IP` | Efecto |
|---|---|
| ausente, `false` o cualquier valor que no sea verdadero | Se publica por la IP |
| `true` (sin importar mayúsculas) | Se oculta también por la IP |

Se creó el 27 oct con valor `false`, y está en `ProyectoFinal/docs/despliegue/infisical-valores.sh`. `secretos_servicios` también la copia a cada `msNN.env`, como todo `/compartidos`; los servicios no la usan.

## Cómo queda `sites-available/default`

| Caso | Server de la IP (`server_name {{ nginx_ip_publica }}`, 80 v4 y v6) | Server del dominio |
|---|---|---|
| Dominio con certificado (hoy) | Documentación; el resto, 301 a `https://<dominio>` (como antes) | Sin documentación |
| Dominio sin certificado todavía | Documentación + la aplicación completa (como antes por la IP) | Sin documentación |
| Sin dominio (`DOMINIO_PUBLICO` vacío o una IP) | No se crea: el principal es el de la IP y lleva la documentación | — |
| `DOCS_OCULTAR_EN_IP=true` | No se crea | Sin documentación |

Cambios en el rol:
- La plantilla mueve el contenido del server principal a la macro `rutas()`, para reutilizarla en el server de la IP sin duplicar texto.
- Variables nuevas:
  - `nginx_ip_publica` (`ansible_host`; `nginx_tls_ip_publica` ahora sale de aquí);
  - `nginx_docs_ocultar_en_ip`;
  - `nginx_ip_es_principal`.
- `tasks/main.yml` crea vacío `snippets/acciones-ud-docs.conf` si inf04 aún no lo instaló, para que el `include` nunca falle.

## Correcciones durante el trabajo

- **IPv6:** el primer server de la IP solo tenía `listen 80`. Una petición que llegaba por `::1` caía en el server por defecto, que sí escucha en `[::]:80`, y no se veía la documentación. Se agregó `listen [::]:80`. En la VPS los clientes llegan por IPv4 a la IP, pero así queda simétrico.
- **Al renderizar la plantilla fuera del rol,** `vars_files` gana sobre `vars` del play: para probar la IP hay que pasarla con `-e` o como variable de tarea, como hacen las pruebas unitarias.

## Verificación

- `make sintaxis`, yamllint `--strict` y ansible-lint (perfil *production*): sin errores. Corrieron desde un venv temporal porque no están instalados en este equipo.
- `tests/unitarias.yml`: ok=33, failed=0, con 4 casos nuevos:
  - TLS + IP;
  - sin certificado;
  - sin dominio;
  - oculta (con `true`, `True` y `false`).
- **Plantilla renderizada en los modos TLS, HTTP y oculto** junto con los snippets reales de inf04: `nginx -t` correcto en los tres. Con curl por `Host`:
  - por la IP, `/ms01/docs/openapi.json` responde 200 (IPv4 e IPv6), salvo cuando se oculta;
  - por el dominio, nunca;
  - en modo TLS, la aplicación por la IP redirige al dominio.

## Pendiente

- Ejecutar el workflow de Ansible después del merge, para que la VPS reciba el server nuevo.
