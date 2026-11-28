# inf05 — Ansible de la VPS de Acciones UD

Configuración del servidor de **Acciones UD** como código, con Ansible.

| Campo | Valor |
|---|---|
| ID | inf05 (gestión de configuración del host); componente nuevo, no estaba en el catálogo v1.0 |
| Servidor | VM de Azure `acciones-ud-vps` (Standard_B2as_v2, 2 vCPU, 8 GB, mexicocentral), Ubuntu 24.04, `172.195.105.49` (inventario `acciones-ud-vps`). Hasta el 13-nov: VPS de OVH `51.161.102.40` |
| Ejecución | GitHub Actions en el runner self-hosted de la organización (etiqueta `acciones-ud`) |
| Validación | `make calidad`: sintaxis, `yamllint`, `ansible-lint` (perfil *production*), `shellcheck` y pruebas; corre también en GitHub Actions en cada PR hacia `main` |

## Qué hace

Deja la VPS en un estado conocido y repetible:

| Rol | Etiqueta | Qué administra |
|---|---|---|
| `base` | `base` | Paquetes base, actualizaciones de seguridad automáticas, zona horaria, swap (2 GB) y `vm.swappiness`. |
| `docker` | `docker` | Repositorio oficial de Docker, Docker Engine y Compose, servicio activo y usuario `ubuntu` en el grupo `docker`. |
| `infisical_compartidos` | `always` | Inicia sesión en Infisical una vez y lee `/compartidos` (`SECRET_APP`, `DOMINIO_PUBLICO`) para los roles siguientes. |
| `nginx` | `nginx` | Nginx del host (inf01) y su server por defecto, con el `include` de las rutas de Acciones UD, `location /` hacia el frontend y la ruta `/api/` de HolaMundo; certificado TLS de Let's Encrypt (certbot) para el dominio público y redirección de HTTP a HTTPS. |
| `acciones_ud` | `acciones_ud` | Carpetas del catálogo en `/srv/acciones-ud/{config,certs,logs,backups,despliegue}` con sus permisos. |
| `bases_datos` | `bases_datos` | db01 PostgreSQL, db03 MongoDB, db04 redis-cache, db05 redis-state y db06 Elasticsearch en contenedores, con una base y un usuario por servicio y sus contraseñas; y el bus de eventos inf02 RabbitMQ con su topología. |
| `secretos_servicios` | `secretos` | `/srv/acciones-ud/config/msNN.env` de cada servicio desde Infisical (`SECRET_APP` compartido + carpeta `/msNN`), y recrea los contenedores cuyos secretos cambiaron. |
| `observabilidad` | `observabilidad` | Logs centralizados y métricas: inf03 Alloy → db07 Loki y db18 Prometheus → inf06 Grafana, con sus dashboards. Grafana solo por la IP en `/grafana/`. |
| `respaldos` | `respaldos` | Respaldo diario de db01 y db03 en db16 (`/srv/acciones-ud/backups`) con copia cifrada (age) en db21, Azure Blob Storage, fuera de la VPS. |
| `github_runner` | `runner` | Runner self-hosted de la organización: lo registra si no existe y lo mantiene activo. |
| `seguridad` | `seguridad` | Firewall `ufw` (solo 22, 80 y 443), fail2ban para SSH, llaves SSH del equipo y acceso por contraseña. |

## Para qué lo hace

- Que la configuración del servidor quede **versionada y revisable por PR**, no hecha a mano por SSH.
- Poder **reconstruir la VPS** desde cero (o una segunda) ejecutando un playbook.
- Endurecer el servidor de forma explícita: hoy acepta SSH por contraseña desde internet.

## Cómo lo hace

### Reparto con inf04

| Repo | Responsabilidad |
|---|---|
| **inf05-Ansible** (este) | El **host**: paquetes, Docker, Nginx base, carpetas, runner, firewall, las **bases de datos** y **RabbitMQ** (proyecto Compose `acciones-ud-datos`). |
| **inf04-Despliegue** | Las **aplicaciones**: `docker-compose.yml`, rutas de Nginx (`snippets/acciones-ud.conf`, `conf.d/acciones-ud-zonas.conf`) y contenedores. Los secretos `config/msNN.env` los escribe ahora el rol `secretos_servicios` de este repo. |

El rol `nginx` crea vacíos los archivos de rutas solo si inf04 aún no los instaló, para que `nginx -t` pase en un servidor nuevo; nunca los sobrescribe.

### Bases de datos (rol `bases_datos`)

Corren en un proyecto de Compose propio, `/srv/acciones-ud/datos/docker-compose.yml` (`acciones-ud-datos`), separado del de inf04 para que un despliegue de aplicaciones nunca recree una base.

| ID | Contenedor | Imagen | Puerto en la VPS | Volumen | Configuración |
|---|---|---|---|---|---|
| db01 | `acciones-ud-db01` | `postgres:18-alpine` | `127.0.0.1:5432` | db08 `pg_primary_data` | Una base y un usuario por servicio (`bd_identidad`→`ms01`, …); `CONNECT` revocado a `PUBLIC`, así cada servicio solo entra a la suya. |
| db03 | `acciones-ud-db03` | `mongo:7.0` | `127.0.0.1:27017` | db10 `mongo_data` | Usuario `root` y uno por servicio: `ms03` y `ms08` escriben en `mdb_mercado` y `mdb_notificaciones`; `ms07` y `ms10` solo leen `mdb_mercado`. |
| db04 | `acciones-ud-db04` | `redis:8-alpine` | `127.0.0.1:6379` | — (volátil) | `allkeys-lru`, sin RDB ni AOF, con contraseña. |
| db05 | `acciones-ud-db05` | `redis:8-alpine` | `127.0.0.1:6380` | db11 `redis_state_data` | `noeviction`, AOF `everysec`, con contraseña. |
| db06 | `acciones-ud-db06` | `docker.elastic.co/elasticsearch/elasticsearch:9.5.5` | `127.0.0.1:9200` | db12 `es_data` | Un nodo, heap de 256 MB (`mem_limit` 640 MB; el catálogo pide 1 GB, no cabe en la VPS). Seguridad activa: superusuario `elastic` y un usuario por servicio; `ms09` solo crea documentos en `auditoria-*` (append-only). Sin TLS, ML ni GeoIP. El rol fija `vm.max_map_count=262144`. |
| inf02 | `acciones-ud-inf02` | `rabbitmq:4-management-alpine` | `127.0.0.1:5672` (AMQP) · `127.0.0.1:15672` (consola) | db14 `rabbitmq_data` | Un nodo con `hostname` fijo `inf02`; topología abajo. |

- **Red:** `acciones-ud-datos`. Desde un contenedor en esa red las bases se alcanzan como `db01:5432`, `db03:27017`, `db04:6379`, `db05:6379` y `db06:9200`, y RabbitMQ como `inf02:5672`.
- **Contraseñas:** nunca están en el repo. La fuente de verdad es **Infisical**, proyecto *DesarrolloAccionesUd*, entorno `prod`, carpeta `/bases-datos` (`POSTGRES_SUPERUSER_PASSWORD`, `MONGO_ROOT_PASSWORD`, `REDIS_CACHE_PASSWORD`, `REDIS_STATE_PASSWORD`, `RABBITMQ_ADMIN_PASSWORD`, `RABBITMQ_SHOVEL_PASSWORD`, `ELASTIC_PASSWORD`, `PG_MSNN`, `ES_MSNN`, `MONGO_MSNN`, `RABBIT_MSNN`). En cada ejecución el rol lee Infisical; si falta una clave la toma de la copia local `/srv/acciones-ud/config/datos.secretos` (0600) o la genera, y la sube a Infisical. De ahí salen `dbNN.env` para los contenedores y `msNN.datos.env` para cada servicio, con `DATABASE_URL`, `JDBC_DATABASE_URL`, `POSTGRES_*`, `MONGO_URL`, `REDIS_CACHE_URL`, `REDIS_STATE_URL`, `ELASTICSEARCH_URL` / `ELASTICSEARCH_USER` / `ELASTICSEARCH_PASSWORD`, `RABBITMQ_*` y `RABBITMQ_URL_CRITICO` / `RABBITMQ_URL_SOPORTE` según lo que use.
- **Acceso de Ansible a Infisical:** identidad de máquina con Universal Auth y permiso de lectura y creación en `prod` `/bases-datos`. Su `client-id` y `client-secret` van en los secretos `INFISICAL_CLIENT_ID` e `INFISICAL_CLIENT_SECRET` de GitHub (el workflow los pasa como variables de entorno); para ejecutar a mano, exportarlas antes de `ansible-playbook`. Sin ellas el rol se detiene.
- **Agregar un servicio:** sumarlo a `postgres_bases`, `mongo_usuarios`, `redis_*_clientes` o `elasticsearch_clientes` en [`roles/bases_datos/defaults/main.yml`](roles/bases_datos/defaults/main.yml) y aplicar; se crean su usuario, su base, su contraseña en Infisical y su archivo de conexión.
- **Rotar una contraseña:** cambiar su valor en Infisical (solo letras y dígitos, porque va dentro de las URL) y aplicar. La del superusuario de PostgreSQL, la de `root` de MongoDB y la de `admin` de RabbitMQ solo se fijan al crear el volumen; para cambiarlas hay que hacerlo también dentro de la base. Borrarla en Infisical no la regenera: se restaura desde la copia local.
- **Consultar desde un equipo:** túnel SSH, por ejemplo `ssh -L 5432:127.0.0.1:5432 ubuntu@51.161.102.40`. La consola de RabbitMQ: `ssh -L 15672:127.0.0.1:15672 ubuntu@51.161.102.40` y abrir `http://localhost:15672` con el usuario `admin`.

### Dominio público y TLS

`DOMINIO_PUBLICO` en Infisical (`prod` `/compartidos`) es el nombre con que se publica la plataforma: **`accionesud.online`** (DNS en OVH). El rol `nginx` lo pone en `server_name` y `secretos_servicios` lo entrega a todos los servicios en `msNN.env`. El frontend no lo necesita: llama a `/api` en el mismo origen.

Si `DOMINIO_PUBLICO` es un nombre (no una IP), el rol `nginx` pide un certificado de **Let's Encrypt** para `accionesud.online` y `www.accionesud.online` (`nginx_tls_dominios`):

1. El server del puerto 80 sirve `/.well-known/acme-challenge/` desde `/var/www/letsencrypt` (desafío *webroot*: certbot no toca la configuración de Nginx).
2. Antes de pedirlo, el rol comprueba que **todos los dominios resuelvan solo a `51.161.102.40`** (`nginx_tls_ip_publica`). Si no, sigue en HTTP y lo avisa en la salida del workflow; así no se gastan los intentos fallidos que Let's Encrypt limita por hora.
3. Con el certificado en `/etc/letsencrypt/live/accionesud.online/`, el server de la aplicación pasa al **443** (HTTP/2, TLS 1.2–1.3, HSTS de un año), `www` redirige a `accionesud.online` y el 80 redirige todo a `https://accionesud.online` salvo el desafío.
4. La renovación la hace el timer `certbot.timer` del paquete; el hook `/etc/letsencrypt/renewal-hooks/deploy/recargar-nginx` recarga Nginx.

Las rutas de inf04 no cambian: se incluyen una sola vez, en el server HTTPS, y `X-Forwarded-Proto` llega como `https`. Para volver a solo HTTP basta con poner la IP en `DOMINIO_PUBLICO`.

### Secretos de los servicios (rol `secretos_servicios`)

Infisical, proyecto *DesarrolloAccionesUd*, entorno **Production** (`prod`, el único: hay un solo servidor), es la fuente de verdad. En cada ejecución el rol:

1. Lee `/compartidos` (debe tener `SECRET_APP`, el secreto de todas las aplicaciones) y `/msNN` de cada servicio (si la carpeta no existe, el servicio solo recibe lo compartido).
2. Arma el archivo de cada servicio: `SECRET_APP`, más una copia con el nombre que espera su framework (`secretos_alias`), más lo propio de `/msNN`, que gana si repite un nombre.

   | Servicio | Copias de `SECRET_APP` |
   |---|---|
   | ms01 | `MS01_MFA_PIMIENTA` |
   | ms02, ms05, ms09, ms10, ms12 | `DJANGO_SECRET_KEY` |
   | ms11 | `SECRET_KEY_BASE` |
   | Los demás | solo `SECRET_APP` |

3. Escribe `/srv/acciones-ud/config/msNN.env` (0600) con los valores entre comillas simples (Compose no interpola `$`). Un valor no puede tener comillas simples ni saltos de línea: un PEM se guarda con `\n` escapados.
4. Recrea solo los servicios cuyo archivo cambió y que ya tienen imagen (`docker compose up -d --no-deps --force-recreate msNN`).

- El archivo se **regenera completo**: lo que se agregue a mano en la VPS se pierde. Todo secreto nuevo va a Infisical.
- Cambiar `SECRET_APP` invalida a la vez las sesiones de Django, las cookies firmadas de Rails y los códigos MFA pendientes de ms01. Usar un solo secreto para todo fue decisión del equipo (25-oct): si se filtra uno, se filtran todos.
- Acceso: la misma identidad de máquina de `bases_datos` (rol `member` del proyecto) lee `/compartidos` y `/msNN`. Para ejecutar a mano sin ella: `INFISICAL_TOKEN=$(infisical user get token --plain) ansible-playbook sitio.yml --tags secretos …`.

### Observabilidad (rol `observabilidad`)

Proyecto de Compose propio (`acciones-ud-observabilidad`, en `/srv/acciones-ud/observabilidad`) con su red interna; ningún ms# entra en ella.

| ID | Contenedor | Imagen | Memoria | Qué hace |
|---|---|---|---|---|
| inf03 | `acciones-ud-inf03` | `grafana/alloy:v1.21.3` | 192 MB | Lee los logs de **todos** los contenedores por el socket de Docker y las métricas del host (exportador `unix`) y de cada contenedor (`cadvisor`). Etiquetas: `servicio` (`ms03`, `db01`, `inf02`…), `contenedor`, `proyecto` y, en los logs, `nivel`. Volumen db17 `alloy_data`. |
| db07 | `acciones-ud-db07` | `grafana/loki:3.7.9` | 256 MB | Logs, retención de 7 días (compactor). Volumen db13 `loki_data`. |
| db18 | `acciones-ud-db18` | `prom/prometheus:v3.15.1` | 256 MB | Métricas por *remote write*, retención de 7 días o 1 GB. Volumen db19 `prometheus_data`. |
| inf06 | `acciones-ud-inf06` | `grafana/grafana:13.2.5` | 192 MB | Interfaz en `127.0.0.1:3000`, publicada por Nginx **solo** en `http://<IP>/grafana/`; por el dominio no existe. Fuentes de datos y dashboards versionados aquí (`files/grafana/`). Volumen db20 `grafana_data`. |

- **Dashboards** (carpeta "Acciones UD"):
  - *Contenedores*: CPU, memoria frente al `mem_limit`, red y OOM por servicio; es la página de inicio.
  - *Host (VPS)*: CPU, RAM, swap, disco, red y carga.
  - *Logs*: volumen y errores por servicio, más el visor filtrable por servicio, nivel y texto.

  Se editan en el repositorio, no en la interfaz.
- **Acceso:** usuario `admin`, con la contraseña `GRAFANA_ADMIN_PASSWORD` de Infisical `prod` `/inf06` (16 caracteres o más; si falta, el rol se detiene). En cada ejecución, el rol comprueba esa contraseña contra la API de Grafana y la aplica si no entra. Así, un cambio en Infisical llega solo.
- **Privilegios de Alloy:** socket de Docker, `/proc`, `/sys`, `/`, `/var/lib/docker` en solo lectura y `pid: host`, que necesita cadvisor para la red de cada contenedor. El socket da control sobre Docker aunque se monte `:ro`; por eso Alloy no publica puertos.
- **Riesgo aceptado:** la IP no tiene certificado, así que el login de Grafana viaja por HTTP sin cifrar. Nginx limita `/grafana/login` (zona `acciones_auth`) y Grafana bloquea por intentos fallidos. Alternativa más segura: un túnel SSH a `127.0.0.1:3000`.
- **Apagar y prender Telegram:** `TELEGRAM_ACTIVO=false` en Infisical `prod` `/compartidos`, y luego correr el playbook (Run workflow → `aplicar`, rol `secretos_servicios`). Recrea los servicios porque cambian sus `.env`. El frontend solo recibe lo listado en `secretos_publicos_frontend`.
- **Apagar y prender Grafana:** `GRAFANA_ACTIVO=false` en Infisical `prod` `/compartidos`, y luego correr el playbook (Run workflow → `aplicar`, etiquetas `nginx,observabilidad`). Se elimina el contenedor inf06 y la ruta `/grafana/`; Loki, Prometheus y Alloy siguen recolectando y el volumen db20 (usuarios, contraseña, preferencias) se conserva. Con `true` (o sin la variable) vuelve con todo lo de antes.

### Respaldos (rol `respaldos`, AUD-184)

Un timer de systemd (`acciones-ud-respaldo.timer`, 03:15 hora de Bogotá) corre `/usr/local/sbin/acciones-ud-respaldo`:

| Paso | Qué hace |
|---|---|
| db01 | `pg_dumpall --globals-only` (roles) y un `pg_dump -Fc` por base. Las bases se descubren en cada ejecución: la de un ms# nuevo entra sola. |
| db03 | `mongodump --archive --gzip` de todas las bases, con las credenciales que ya tiene el contenedor. |
| Cifrado | `age -r $AGE_DESTINATARIO` (llave **pública**). La privada nunca está en la VPS: quien la toma no puede leer respaldos viejos. |
| db16 | `/srv/acciones-ud/backups/AAAA-MM-DD/` con `manifiesto.sha256`; se conservan 7 días (`respaldos_retencion_dias`). |
| db21 | Sube cada archivo a Azure Blob con `Content-MD5` (Azure lo verifica) y el sha256 como metadato; el manifiesto va de último, así que su presencia indica un respaldo completo. |

- **Configuración:** Infisical `prod` `/respaldos`: `AZURE_BLOB_CUENTA`, `AZURE_BLOB_CONTENEDOR`, `AZURE_BLOB_SAS` (solo el token, permisos Crear y Escribir, restringido a la IP de la VPS) y `AGE_DESTINATARIO`. Sin ellos el respaldo queda solo local, y con Azure pero sin llave age **no sube nada en claro**.
- **A mano:** `sudo systemctl start acciones-ud-respaldo && journalctl -u acciones-ud-respaldo -n 20`; el estado del último queda en `/srv/acciones-ud/backups/ultimo-respaldo`.
- **Prueba de restauración** (desde un equipo con Docker, nunca en la VPS):

  ```bash
  AZURE_BLOB_SAS_LECTURA='sp=r&...' scripts/verificar-respaldo.sh --llave ~/respaldos.key 2026-11-09
  ```

  Descarga, compara el sha256 con el manifiesto, descifra, restaura db01 en un `postgres:18-alpine` y db03 en un `mongo:7.0` temporales e imprime tablas, filas y documentos por base.
- **Pendiente:** snapshots de db06 Elasticsearch (desplegado el 10-nov para ms09) hacia otro contenedor de db21.

### Calidad y pruebas

```bash
make dependencias   # colecciones de requirements.yml
make calidad        # sintaxis + yamllint + ansible-lint + shellcheck + pruebas unitarias (tests/unitarias.yml)
INFISICAL_TOKEN=$(infisical user get token --plain) make integracion   # rol contra Infisical real, en una carpeta temporal
```

`make calidad` corre también en `.github/workflows/calidad.yml` (servidores de GitHub) en cada PR hacia `main`. Las pruebas no tocan la VPS ni Docker (los respaldos usan dobles de `docker`, `curl` y `age` en `tests/respaldos/`).

### Bus de eventos inf02 (RabbitMQ)

El rol declara toda la topología por la API de administración, a partir de `inf02_publicadores` e `inf02_consumidores` en [`roles/bases_datos/defaults/main.yml`](roles/bases_datos/defaults/main.yml), que siguen el catálogo de eventos (sección 7). Los servicios **no crean** exchanges ni colas: las usan (o las declaran en modo pasivo, o con los mismos argumentos).

| Elemento | `/critico` | `/soporte` |
|---|---|---|
| Exchanges | `acciones.eventos` (topic) · `acciones.dlx` (direct) | igual |
| Clave de enrutamiento | El nombre del evento: `OrdenEjecutada`, `MercadoAbierto`… | igual |
| Colas | `msNN.eventos` de ms01, ms04, ms05, ms06 | `msNN.eventos` de ms07, ms08, ms09, ms10, ms12, ms13 |
| DLQ | `msNN.eventos.dlq` por cola (rechazo sin reencolar o desborde) | igual |
| Límite (política `limite-colas`) | 10 000 mensajes, `reject-publish`: el publicador recibe *nack* y reintenta desde su outbox | 20 000 mensajes, `drop-head`: el más viejo va a la DLQ |
| Shovel | `critico-a-soporte`: la cola `shovel.soporte` (enlazada con `#`, 50 000 mensajes, `drop-head`) se copia a `acciones.eventos` de `/soporte` con su clave original y `ack-mode: on-confirm` | recibe todo lo de `/critico` |

- **Usuarios:** `admin` (consola), `shovel` y uno por servicio (`msNN`). El publicador solo puede escribir en `acciones.eventos`; el consumidor además lee y redeclara sus colas `msNN.*`. Nadie más entra a un vhost que no usa (ms03, por ejemplo, no tiene acceso a `/critico`).
- **Colas clásicas durables** (un nodo); al pasar a clúster de 3 nodos, como prevé el catálogo, migrar a *quorum queues*.
- **Publisher confirms:** los publicadores deben activarlos (`confirm_delivery`, `publisher-confirm-type: correlated`…) para que el outbox solo marque como enviado lo que el broker aceptó.
- **Agregar un evento o un consumidor:** editar las dos listas y aplicar. La importación solo crea o actualiza; un enlace o una cola que se quite de las listas se borra a mano en la consola.
- **Memoria:** contenedor de 384 MB con alarma de memoria en 256 MiB, para que RabbitMQ frene a los publicadores antes de que Docker lo mate.

### Workflow ([`.github/workflows/ansible.yml`](.github/workflows/ansible.yml))

| Evento | Modo |
|---|---|
| Push a `dev` o pull request | **Prueba**: `--check --diff`, muestra lo que cambiaría sin tocar nada. |
| Push a `main` | **Aplica** los cambios. |
| *Actions ▸ Ansible ▸ Run workflow* | Elegir modo (`prueba`/`aplicar`) y roles por etiqueta. |

Corre en la propia VPS con `--connection=local` y `sudo`, así que no hay llaves SSH ni contraseñas en GitHub; el único secreto en GitHub es la identidad de máquina de Infisical (la usan `bases_datos` y `secretos_servicios`).

### Ejecución manual desde un equipo

```bash
pip install ansible-core
ansible-galaxy collection install -r requirements.yml

ansible-playbook sitio.yml --check --diff --ask-pass   # prueba (pide la contraseña SSH; requiere sshpass)
ansible-playbook sitio.yml --ask-pass                  # aplica
ansible-playbook sitio.yml --tags nginx --ask-pass     # solo un rol
```

Con llave SSH registrada en `ssh_llaves_autorizadas` se omite `--ask-pass`.

### Servidor nuevo

El runner se registra con un token de la organización (dura una hora):

```bash
TOKEN=$(gh api -X POST orgs/FinalPatrones/actions/runners/registration-token --jq .token)
ansible-playbook sitio.yml --ask-pass -e runner_token=$TOKEN
```

Luego se hace push a `main` de `inf04-Despliegue` y de cada `msNN-*` para desplegar las aplicaciones.

## Variables principales ([`inventory/group_vars/vps.yml`](inventory/group_vars/vps.yml))

| Variable | Valor | Uso |
|---|---|---|
| `zona_horaria` | `America/Bogota` | Zona horaria del host. |
| `swap_tamano_mb` | `2048` | Tamaño del swap; `0` para no crearlo. |
| `nginx_holamundo_api` | `true` | Conserva `location /api/` hacia HolaMundo. |
| `nginx_frontend_upstream` | `http://127.0.0.1:8100` | `location /` hacia el contenedor del frontend (repo FrontEnd); `""` vuelve a servir `/var/www/html`. |
| `firewall_puertos_tcp` | `[22, 80, 443]` | Únicos puertos abiertos. |
| `ssh_llaves_autorizadas` | `[]` | Llaves públicas del equipo para el usuario `ubuntu`. |
| `ssh_password_autenticacion` | `true` | Pasar a `false` **solo** cuando todos tengan llave registrada. |

## Recomendaciones pendientes

1. **Conectar los ms# a las bases (inf04):** en `docker-compose.yml` declarar la red externa `acciones-ud-datos`, unirla a los servicios que usan bases y agregar `{ path: /srv/acciones-ud/config/msNN.datos.env, required: false }` a su `env_file`.
2. Registrar las llaves SSH de los cuatro integrantes en `ssh_llaves_autorizadas` y luego desactivar el acceso por contraseña.
3. Cambiar la contraseña actual del usuario `ubuntu`.
4. Apuntar el registro A de `accionesud.online` y `www` a `51.161.102.40` en OVH (hoy van a `213.186.33.5`, el estacionamiento de OVH) y no crear un registro AAAA que apunte a otro lado; hasta entonces no se emite el certificado.
5. Completar las bases: db02 hoy es lógica (`db02_host: db01`, misma base del servicio; la VPS no aguanta una réplica por streaming), respaldos diarios de db01 y db03 hacia db16 y su copia fuera de la VPS.
6. inf02 está en la red `acciones-ud-datos`, no en `backend` como dice el catálogo, para que los ms# lo alcancen por la misma red que las bases; actualizar el catálogo o separarlo cuando exista la red `backend` compartida.

## Licencia

Software propietario. © 2026 Daniel Mateo Ballesteros Molina, Carlos Alberto Barriga Gamez, Laura Culma y Alejandro Nuñez. Todos los derechos reservados.

No se permite usar, copiar, modificar, distribuir ni desplegar este código sin autorización escrita de los titulares. El docente y los evaluadores de la Universidad Distrital pueden consultarlo y ejecutarlo para revisarlo y calificarlo. Las dependencias de terceros conservan sus propias licencias. Las condiciones completas están en [`LICENSE`](LICENSE).
