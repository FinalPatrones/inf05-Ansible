# 2026-11-03 · Grafana sin memoria suficiente saturó la VPS

Rama: `fix/inf05/observabilidad/arranque-lento-grafana`.

## Qué pasó

1. El primer despliegue (PR #9, run `41582364859`) falló en "Levantar la observabilidad y esperar a que esté sana": `application not healthy after 5m0s`.
   - db07, db18 e inf03 quedaron sanos; inf06 Grafana no.
   - Según su log, abrió el puerto (`HTTP Server Listen … subUrl=/grafana`) a las 05:23:04, **8 minutos** después de empezar, con pausas de casi un minuto entre pasos triviales.
2. Con Grafana ya arriba, `top` en la VPS mostró:
   - **76,8 % de CPU en el kernel** (`sy`), 5,5 % de `wa` y carga de 5,8;
   - `kswapd0` y `kcompactd0` activos y el swap en 1,77 de 2 GB;
   - Grafana al 78 % de CPU con solo 43 MB en RAM, y Alloy al 54 % con 23 MB.

   El host tenía 2,1 GB disponibles: el problema eran los topes por contenedor. Con swap permitido (por defecto, el doble de `mem_limit`), un contenedor en su tope no falla: pagina. Grafana y Alloy vivían en swap (*thrashing*) y arrastraban a toda la VPS.

## Mediciones (local, 3 nov)

| Medición | Resultado |
|---|---|
| Grafana 13.2.5, primer arranque con base nueva, `-m 384m --memory-swap 384m` | listo en 17 s; `memory.peak` 384 MiB (el tope); **274 MiB en reposo**; sin OOM |
| cadvisor en Alloy, 90 s, todas las métricas | 1,1 s de CPU, 63 MiB |
| cadvisor en Alloy, 90 s, `enabled_metrics = [cpu, memory, network, oom_event]` | 0,8 s de CPU, 60 MiB |

El tope de 192 MB de Grafana era imposible: en reposo necesita 274 MiB. cadvisor no era la causa principal. El 54 % de Alloy en la VPS se explica por el swap, aunque limitar las métricas evita recorrer `/var/lib/docker` para el uso de disco, en un disco más lento que el local.

## Corrección

- **Sin swap:** `memswap_limit = mem_limit` en los cuatro contenedores. Si uno llega a su tope, Docker lo reinicia (y el panel de OOM lo muestra) en vez de dejarlo paginando.
- **Topes medidos:** Grafana 192 → **512 MB**; Alloy 192 → **256 MB**, porque en la VPS lee más contenedores que en local; Loki y Prometheus siguen en 256 MB. El consumo real esperado es de unos 600 MB (Grafana ~274, Loki ~126, Prometheus ~59, Alloy ~120), con 2,1 GB disponibles.
- **cadvisor:** `enabled_metrics = ["cpu", "memory", "network", "oom_event"]`, lo que usan los dashboards. `housekeeping_interval` no existe en Alloy v1.21 (`unrecognized attribute name`).
- **Arranque:** healthcheck de inf06 con `start_period: 600s` y `obs_espera_segundos: 900` en Ansible, por si un arranque vuelve a ser lento.

## Verificación

- Compose renderizado válido; `config.alloy` validado con `alloy fmt`, y `enabled_metrics` aceptado por `alloy run` v1.21.3.
- Sintaxis, `yamllint --strict` y `ansible-lint` (perfil *production*) sin hallazgos; unitarias ok=37, failed=0.

## Despliegue

PR #10, run `41584452371`: `failed=0` (05:31:58 → 05:41:27 UTC).
- `/grafana/api/health` responde en 0,3 s por la IP; por el dominio, `/grafana/` sirve el frontend.
- La comprobación de la contraseña entró con la de Infisical, así que no hizo falta reiniciarla.
- Pendiente: revisar `top` y el dashboard *Contenedores* (panel "Memoria frente a su mem_limit" y OOM) en los próximos días.
