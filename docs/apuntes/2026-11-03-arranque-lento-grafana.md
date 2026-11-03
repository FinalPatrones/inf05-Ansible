# 2026-11-03 · Grafana tardó 8 minutos en arrancar en la VPS

Rama: `fix/inf05/observabilidad/arranque-lento-grafana`.

## Qué pasó

El primer despliegue de la observabilidad (PR #9, run `41582364859`) falló en "Levantar la observabilidad y esperar a que esté sana": `application not healthy after 5m0s`.

- db07, db18 e inf03 quedaron sanos; el que no llegó a sano fue **inf06 Grafana**.
- Según su log, empezó a cargar módulos a las 05:15:25 y abrió el puerto (`HTTP Server Listen address=[::]:3000 subUrl=/grafana`) a las **05:23:04**.
- Entre pasos triviales hubo pausas de casi un minuto ("App initialized" 05:17:53 → 05:21:18). Con el tope de 192 MB y la VPS ya en swap, el contenedor pasó el arranque paginando. En local, sin presión de memoria, arrancó en unos 20 s.
- Los `database is locked (SQLITE_BUSY)` son reintentos normales de SQLite.

Grafana terminó de arrancar sin intervención: `http://51.161.102.40/grafana/api/health` respondía `{"database":"ok","version":"13.2.5"}`, y por el dominio `/grafana/` sirve el frontend. Pero el rol se detuvo: las tareas siguientes (espera de Loki, comprobación de la contraseña) y los roles `github_runner` y `seguridad` no corrieron en esa ejecución.

## Corrección

- `obs_grafana_memoria`: 192 MB → **320 MB**. Los demás topes no cambian: son límites, no reservas, y bajarlos sin medir en la VPS solo arriesga un OOM.
- Healthcheck de inf06 con `start_period: 600s`: los fallos durante el arranque no cuentan.
- `obs_espera_segundos: 900`: Ansible espera hasta 15 min en vez de 5.

## Verificación

- El compose renderizado es válido (topes: Grafana 320 MB, Loki y Prometheus 256 MB, Alloy 192 MB).
- Sintaxis, `yamllint --strict` y `ansible-lint` (perfil *production*) sin hallazgos; unitarias ok=37, failed=0.

## Después del merge

Como cambia el `mem_limit`, Grafana se recrea y arranca de nuevo. Con la base ya migrada (volumen db20) debería tardar menos. Revisar `docker stats --no-stream acciones-ud-inf06` y el dashboard *Contenedores* (panel "Memoria frente a su mem_limit") para ajustar los topes con datos reales.
