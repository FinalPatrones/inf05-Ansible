# 2026-11-03 · Observabilidad: logs centralizados y métricas con Grafana por la IP

Rama: `feat/inf05/observabilidad/grafana-loki-prometheus`.

## Decisiones

1. **Alcance: logs centralizados y métricas** (pedido el 3 nov). La VPS tiene 3,8 GB de RAM, 2,2 GB disponibles y 1,4 GB de swap en uso. Por eso el stack tiene cuatro contenedores con límites que suman 896 MB; en la prueba local usaron bastante menos.
2. **inf03 Alloy hace todo el trabajo de recolección**, con sus exportadores integrados: logs de Docker, `prometheus.exporter.unix` (host) y `prometheus.exporter.cadvisor` (contenedores). No hacen falta node-exporter ni cAdvisor como contenedores aparte.
3. **Los logs se leen del socket de Docker, no de db15** (`/srv/acciones-ud/logs`). El catálogo dice que Alloy lee los archivos diarios de db15, pero hoy ningún servicio los escribe: todos escriben a la salida de Docker. Leer por el socket cubre los 14 ms#, las bases, inf02 y el frontend sin cambiar ningún servicio. Si más adelante se escriben archivos en db15 (los necesita ms14), se agrega un `loki.source.file`.
4. **IDs nuevos**, porque el catálogo no los tenía (propuesta para el catálogo):
   - **inf06 · Grafana**: interfaz de observabilidad;
   - **db18 · Prometheus**: almacén de métricas;
   - **db19 · `prometheus_data`** y **db20 · `grafana_data`**: volúmenes con nombre.

   Se usan los existentes inf03 (Alloy), db07 (Loki), db13 (`loki_data`) y db17 (`alloy_data`).
5. **Red propia** (`acciones-ud-observabilidad`), no `datos`. El catálogo pone db07 en `datos`, pero nadie más necesita alcanzarlo todavía. Cuando llegue ms14, que lee Loki, se le da acceso a db07.
6. **Grafana solo por la IP**, igual que la documentación OpenAPI (§10): `location /grafana/` en el *server* de la IP del rol `nginx`, nunca en el del dominio.
   - Ese *server* existe si hay documentación **o** Grafana. Antes dependía solo de `DOCS_OCULTAR_EN_IP`.
   - `/grafana/login` lleva el límite de la zona `acciones_auth` (30/min) y `/grafana/api/live/` lleva WebSocket.
7. **Contraseña del administrador**: `GRAFANA_ADMIN_PASSWORD` en Infisical `prod` `/inf06`. `GF_SECURITY_ADMIN_PASSWORD` solo vale al crear la base de Grafana. Por eso el rol **comprueba en cada ejecución** la contraseña contra `GET /grafana/api/user` y, si responde 401, la aplica con `grafana cli admin reset-admin-password --password-from-stdin`.
8. **Retención de 7 días** en Loki y Prometheus; Prometheus además con un tope de 1 GB.
9. Loki no tiene healthcheck: su imagen no trae shell ni `wget`. El rol espera su `/ready` desde inf06 con reintentos.

## Hallazgos en las pruebas

- cadvisor necesita `/var/lib/docker:ro`, o no identifica a los contenedores (`failed to identify the read-write layer ID`).
- También necesita `pid: host` para la red por contenedor: la lee en `/proc/<pid>/net` del proceso de cada uno. No suma permisos frente al socket de Docker.
- En las plantillas de Alloy el pipe pasa el valor como último argumento: `TrimSuffix "ing"` en un pipe deja todo en `"ing"`. Se usa `TrimSuffix (ToLower .Value) "ing"`.
- La primera versión de la tarea de la contraseña tenía dos fallas:
  - `docker exec` sin `-i` no pasa el `stdin`;
  - la tarea solo corría cuando cambiaba `inf06.env`, así que un fallo no se reintentaba nunca.

  Las dos se corrigieron con la comprobación del punto 7.
- `tests/unitarias.yml` esperaba que con `DOCS_OCULTAR_EN_IP=true` no existiera el *server* de la IP. Esa prueba ahora fija `nginx_grafana: false`, y se agregaron 4 pruebas de Grafana.

## Verificación (local, Docker en Fedora)

- `sitio.yml` y las pruebas: sintaxis correcta, `yamllint --strict` y `ansible-lint` (perfil *production*) sin hallazgos; unitarias ok=37, failed=0.
- **Stack** con las plantillas renderizadas:
  - Loki recibió logs con `servicio` y `nivel` (`error`, `info`);
  - Prometheus recibió las métricas del host y de cada contenedor (unas 3.300 series);
  - en Grafana, las dos fuentes de datos responden `OK` y los 3 dashboards están en "Acciones UD";
  - de las **31 consultas** de los dashboards, **30** devolvieron datos. La que no ("Advertencias") no tenía advertencias que contar.
- **El rol con `ansible-playbook`** (contenedor con el socket de Docker e Infisical simulado):
  - 1.ª ejecución: aplicó la contraseña sobre un volumen que tenía otra;
  - 2.ª ejecución: `changed=0`;
  - 3.ª, con otra contraseña en Infisical: la aplicó; la nueva entra y la vieja da 401.
- **Nginx 1.28** con la plantilla renderizada como en la VPS (dominio + TLS + IP) y los *snippets* de inf04: `nginx -t` correcto en tres variantes (con dominio, con la documentación oculta, sin dominio).
  - Por la IP: `/grafana/login` 200, `/grafana/api/health` ok, login y dashboards por la API.
  - Por el dominio: `/grafana/` no llega a Grafana (cae en el frontend).
- En Fedora la prueba usó `security_opt: label=disable` por SELinux y el puerto 3300 (el 3000 lo ocupa otro contenedor). Nada de eso va en el rol: la VPS es Ubuntu.

## Pendiente

- ~~Crear `GRAFANA_ADMIN_PASSWORD` en Infisical `prod` `/inf06`~~: la creó Mateo el 3 nov (31 caracteres, verificada por la API v4).
- Antes del merge, confirmar que el puerto 3000 de la VPS esté libre (`ss -ltnp | grep :3000`).
- Agregar inf06, db18, db19 y db20 al catálogo de arquitectura.
