# Logs técnicos: db15 diario y Alloy → Loki verificado (AUD-176 · S6-10a) — 12 nov 2026

## Estado encontrado

- **inf03 Alloy → db07 Loki ya funcionaba** (rol `observabilidad`):
  - Alloy lee los logs de **todos** los contenedores por el socket de Docker (`loki.source.docker`), con las etiquetas `servicio`, `contenedor`, `proyecto` y `nivel`.
  - Loki los guarda con retención de 168 h (`obs_retencion_horas`) aplicada por el compactor.
  - Las posiciones viven en el volumen `alloy_data`, que es **db17** del catálogo.
  - En producción, el 12-nov, Loki tenía las 28 etiquetas `contenedor` de los servicios en ejecución y niveles `debug`, `info`, `warn`, `error` y `fatal`.
- **db15 (`/srv/acciones-ud/logs`) estaba vacío.** Los ms# escriben a stdout, como corresponde en contenedores, y nadie generaba los archivos diarios. ms14 (rama de Carlos, S5-14) ya los lee desde `/srv/acciones-ud/logs/{servicio}/{servicio}-AAAA-MM-DD.log`, pero su contenedor ni siquiera montaba esa carpeta.
- **PV-04 (Promtail frente a Alloy):** Grafana declaró Promtail obsoleto en favor de Alloy, con fin de soporte en 2026 según su anuncio. El proyecto ya usa Alloy (`grafana/alloy:v1.21.3`), así que no hay nada que migrar.

## Decisión

No se cambian los 14 servicios para que escriban archivos. Un **volcado horario** genera db15 desde Docker:

- **Script:** `roles/observabilidad/files/acciones-ud-logs-diarios`, ejecutado por el timer de systemd `acciones-ud-logs-diarios`, que corre al minuto 2 de cada hora con `Persistent=true`.
- **Qué hace:** por cada contenedor `acciones-ud-*`, escribe lo de la hora anterior completa (`docker logs --since/--until`) en `{servicio}/{servicio}-AAAA-MM-DD.log` (UTC).
- **Idempotente:** guarda la última hora volcada en `.ultima-hora`. Después de una caída recupera hasta 24 horas.
- **Formato:** cada línea va tal cual la escribe el servicio, que es lo que parsean los formatos de ms14. `LOGS_CON_HORA=1` antepone la hora de Docker para los servicios que no escriben la suya.
- **Limpieza:** borra los archivos con más de `obs_logs_dias` (30) días. Duran más que en Loki porque son la entrada de reproceso de ms14.
- **Alloy no lee db15:** seguiría la misma fuente dos veces y duplicaría las líneas en Loki. Ambas copias salen de Docker de forma independiente: si Loki cae, db15 sigue completo, y al revés.
- **Diferencia con el catálogo:** el catálogo dice "inf03 lee los archivos de db15". En la práctica, inf03 lee la misma fuente que db15 (la salida de Docker) y db15 queda para ms14. Ajustarlo en el catálogo y en el SAD (AUD-177).
- **inf04:** ms14 monta `/srv/acciones-ud/logs` en solo lectura (PR aparte).

## Verificación

- **`make calidad`:**
  - sintaxis, yamllint y ansible-lint (perfil production, 0 fallas);
  - shellcheck con `koalaman/shellcheck:v0.11.0`;
  - pruebas unitarias con `failed=0`; 6 tareas nuevas con un doble de `docker`: archivo del día, idempotencia, contenedor que falla, corte de día UTC, recuperación con tope y limpieza a 30 días.
- **Docker real:** un contenedor de prueba escribió 6 líneas y quedaron en `ms99/ms99-2026-11-12.log`. Una segunda corrida no volvió a escribirlas.
- **Loki 3.7.9 y Alloy v1.21.3 en local**, con el `loki.yaml` y el bloque de logs del `config.alloy` de este rol:
  - `loki -verify-config` correcto;
  - 40 líneas generadas aparecen en Loki (LogQL `{servicio="prueba-ms99"}`), con `nivel="error"`;
  - al **reiniciar Alloy siguen siendo 40**: no relee;
  - con Alloy **detenido 25 s** mientras otro contenedor escribía 60 líneas, al arrancar llegan **60 de 60**: no pierde.

## Al desplegar

1. Fusionar este PR y el de inf04 (montaje de db15 en ms14).
2. Correr el workflow de Ansible con el tag `observabilidad`. Instala el script y el timer, y crea `/srv/acciones-ud/logs`.
3. Comprobar en la VPS:
   - `systemctl list-timers acciones-ud-logs-diarios`;
   - `sudo systemctl start acciones-ud-logs-diarios`;
   - `ls /srv/acciones-ud/logs/*/`.
