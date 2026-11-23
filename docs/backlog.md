# Backlog — inf05 Ansible

Tareas propias de este repositorio. Las globales y de interoperabilidad están en `ProyectoFinal/backlog.md`.

Estados: `[ ]` pendiente · `[~]` en curso · `[x]` hecho (con fecha).

## Hecho

- [x] 22-nov · `DatosIdentificacionActualizados` enlazado a `ms05.eventos` y `CuentaBrokerActualizada` / `ActualizacionBrokerRechazada` a `ms01.eventos` en `/critico` (S6-36). Rama `fix/inf05/eventos/datos-identificacion-actualizados`. Apunte `2026-11-22-datos-identificacion-actualizados.md`.
- [x] 15-nov · Usuario `ms14` append-only en db06 (`logs-*`) para la tubería de logs (AUD-207, S6-10b). Rama `feat/inf05/bases-datos/db06-usuario-ms14`. Apunte `2026-11-15-db06-usuario-ms14.md`.
- [x] 14-nov · El respaldo deja `logs/respaldos/estado.json` (0644) con el resultado, la etapa en que falló y si llegó a Azure, para que la administración lo vea (ms14 `GET /admin/tuberia/respaldos`). Rama `feat/inf05/respaldos/estado-json`. Apunte `2026-11-14-estado-respaldo.md`.
- [x] 13-nov · Llaves SSH del equipo (Mateo, Laura, Alejandro y Carlos) en `ssh_llaves_autorizadas` para la VM de Azure; las privadas se entregan a cada uno fuera del repo. Rama `feat/inf05/seguridad/llaves-ssh-equipo`.
- [x] 12-nov · **db15 logs planos diarios (AUD-176):** timer `acciones-ud-logs-diarios` (rol `observabilidad`) que vuelca cada hora la salida de cada contenedor a `/srv/acciones-ud/logs/{servicio}/{servicio}-AAAA-MM-DD.log`, idempotente, con limpieza a 30 días. Alloy → Loki verificado (etiquetas `servicio` y `nivel`, sin relectura ni pérdida al reiniciar). Rama `feat/inf05/observabilidad/logs-diarios-db15`. Apunte `2026-11-12-logs-diarios-db15.md`.
- [x] 12-nov · `DatosBrokerActualizados` (ms01, E34) enlazado a `ms05.eventos` en `/critico`: corrección de datos de una cuenta rechazada por Alpaca. Rama `fix/inf05/eventos/datos-broker-actualizados`.
- [x] 09-nov · `TransferenciaRechazada` (ms05) enlazado a `ms06.eventos` en `/critico`: compensación de la saga de fondos. ms08 y ms09 lo reciben por el Shovel (`#`). Rama `fix/inf05/eventos/transferencia-rechazada`.
- [x] 08-nov · `PortafolioActualizado` enlazado a la cola `ms13.eventos` de `/soporte` (lo listan los contratos de ms06 y ms13; faltaba en `inf02_consumidores`). Rama `fix/inf05/bases-datos/ms13-portafolio-actualizado`.
- [x] 05-nov · `secretos_servicios` escribe `frontend.env` solo con `secretos_publicos_frontend`, nunca con `SECRET_APP`. Apunte `2026-11-05-frontend-env.md`.
- [x] 28-oct · Corregido el modo del workflow: "Run workflow → aplicar" corría con `--check` (`MODO: true` por la prioridad de `&&` sobre `||`).
- [x] 27-oct · Server de la IP pública con la documentación OpenAPI (`snippets/acciones-ud-docs.conf`); el dominio no la publica. `DOCS_OCULTAR_EN_IP` (Infisical `/compartidos`) la oculta.
- [x] 25-oct · Rol `secretos_servicios`: `msNN.env` desde Infisical (`SECRET_APP` compartido + `/msNN`) y recreación de los servicios afectados.
- [x] 25-oct · `Makefile` y workflow `calidad.yml` (yamllint + ansible-lint + pruebas) en los PR hacia `main`.
- [x] 26-oct · `DOMINIO_PUBLICO` desde Infisical en el `server_name` (rol `infisical_compartidos`).
- [x] 02-nov · `/ms03` en Infisical (Alpaca por referencia a `/ms05`) y prueba de integración corregida: la aserción de ms03 ya fallaba por las variables nuevas de `/compartidos`. Apunte `2026-11-02-secretos-ms03-alpaca.md`.
- [x] 03-nov · Rol `observabilidad`: inf03 Alloy (logs de Docker y métricas del host y de los contenedores) → db07 Loki y db18 Prometheus → inf06 Grafana con 3 dashboards, solo por la IP en `/grafana/`. Apunte `2026-11-03-observabilidad.md`.
- [x] 03-nov · Observabilidad sin swap y con topes medidos (Grafana 512 MB, Alloy 256 MB), cadvisor con solo las métricas que se usan, `start_period` de 10 min y espera de 15 min. Con 192 MB, Grafana vivió en swap y saturó la VPS. Apunte `2026-11-03-arranque-lento-grafana.md`.
- [x] 03-nov · `GRAFANA_ACTIVO` (Infisical `/compartidos`) apaga o prende Grafana sin perder sus datos; la recolección sigue. Apunte `2026-11-03-grafana-apagable.md`.

- [x] 08-nov · ms08 en `redis_cache_clientes` (avisos en tiempo real vía ms13). Apunte `2026-11-08-ms08-redis-cache.md`.

## Pendiente

- [ ] Primera aplicación en la VPS tras el merge: revisar en el `--check` del PR qué servicios se recrean. Los Django dejarán de usar la clave aleatoria de `instalar.sh` (se cierran sesiones, que hoy no existen).
- [ ] Registrar llaves SSH del equipo y desactivar el acceso por contraseña (recomendación 2 del README).
- [~] TLS con Let's Encrypt para `accionesud.online` (rol `nginx`, 26-oct). Falta: registro A en OVH hacia la VPS, `DOMINIO_PUBLICO=accionesud.online` en Infisical y ejecutar el workflow.
- [x] db02 lógica: `DB02_*` en `msNN.datos.env` apuntando a la base del servicio en db01 (ms04). Sin réplica física por memoria de la VPS.
- [x] 08-nov · ms06 en `db02_clientes`: portafolio, PyG y movimientos de ms06 leen de db02 (AUD-152, rama `feat/inf05/bases-datos/db02-ms06`).
- [~] 08-nov · Respaldos de db01/db03 hacia db16 con copia cifrada en db21 Azure Blob (rol `respaldos`, AUD-184, rama `feat/inf05/respaldos/db16-azure-blob`). Falta: llaves age y SAS en Infisical `/respaldos`, aplicar en la VPS y la prueba de restauración desde Azure.
- [x] 10-nov · db06 Elasticsearch 9.5.5 de un nodo (heap 256 MB) con usuario `ms09` append-only en `auditoria-*` (S5-03). Apunte `2026-11-10-db06-elasticsearch.md`.
- [ ] Snapshots de db06 Elasticsearch hacia db21 (`path.repo` en db16).
- [ ] Alerta de Grafana por disco de db12 (`es_data`) antes de la marca de agua de Elasticsearch (95 % deja los índices en solo lectura).
- [ ] Alerta de Grafana si `acciones-ud-respaldo.service` falla o `ultimo-respaldo` tiene más de 26 h.
- [ ] Reutilizar el inicio de sesión de Infisical entre `bases_datos` y `secretos_servicios` (hoy cada rol inicia su propia sesión).
- [x] 03-nov · Infisical `prod` `/inf06`: `GRAFANA_ADMIN_PASSWORD` creada (31 caracteres).
- [ ] Alertas de Grafana (memoria del host, OOM, contenedor caído, errores por servicio) con un canal de aviso.
- [ ] Ajustar los topes de la observabilidad con lo que muestre el panel "Memoria frente a su mem_limit" tras unos días en la VPS.
