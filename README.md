# inf05 — Ansible de la VPS de Acciones UD

Configuración del servidor de **Acciones UD** como código, con Ansible.

| Campo | Valor |
|---|---|
| ID | inf05 (gestión de configuración del host); componente nuevo, no estaba en el catálogo v1.0 |
| Servidor | VPS Ubuntu 26.04, `51.161.102.40` (inventario `acciones-ud-vps`) |
| Ejecución | GitHub Actions en el runner self-hosted de la organización (etiqueta `acciones-ud`) |
| Validación | `ansible-lint` perfil *production* |

## Qué hace

Deja la VPS en un estado conocido y repetible:

| Rol | Etiqueta | Qué administra |
|---|---|---|
| `base` | `base` | Paquetes base, actualizaciones de seguridad automáticas, zona horaria, swap (2 GB) y `vm.swappiness`. |
| `docker` | `docker` | Repositorio oficial de Docker, Docker Engine y Compose, servicio activo y usuario `ubuntu` en el grupo `docker`. |
| `nginx` | `nginx` | Nginx del host (inf01) y su server por defecto, con el `include` de las rutas de Acciones UD y la ruta `/api/` de HolaMundo. |
| `acciones_ud` | `acciones_ud` | Carpetas del catálogo en `/srv/acciones-ud/{config,certs,logs,backups,despliegue}` con sus permisos. |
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
| **inf05-Ansible** (este) | El **host**: paquetes, Docker, Nginx base, carpetas, runner, firewall. |
| **inf04-Despliegue** | Las **aplicaciones**: `docker-compose.yml`, rutas de Nginx (`snippets/acciones-ud.conf`, `conf.d/acciones-ud-zonas.conf`), secretos `config/msNN.env` y contenedores. |

El rol `nginx` crea vacíos los archivos de rutas solo si inf04 aún no los instaló, para que `nginx -t` pase en un servidor nuevo; nunca los sobrescribe.

### Workflow ([`.github/workflows/ansible.yml`](.github/workflows/ansible.yml))

| Evento | Modo |
|---|---|
| Push a `dev` o pull request | **Prueba**: `--check --diff`, muestra lo que cambiaría sin tocar nada. |
| Push a `main` | **Aplica** los cambios. |
| *Actions ▸ Ansible ▸ Run workflow* | Elegir modo (`prueba`/`aplicar`) y roles por etiqueta. |

Corre en la propia VPS con `--connection=local` y `sudo`, así que no hay llaves SSH ni contraseñas en GitHub.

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
| `firewall_puertos_tcp` | `[22, 80, 443]` | Únicos puertos abiertos. |
| `ssh_llaves_autorizadas` | `[]` | Llaves públicas del equipo para el usuario `ubuntu`. |
| `ssh_password_autenticacion` | `true` | Pasar a `false` **solo** cuando todos tengan llave registrada. |

## Recomendaciones pendientes

1. Registrar las llaves SSH de los cuatro integrantes en `ssh_llaves_autorizadas` y luego desactivar el acceso por contraseña.
2. Cambiar la contraseña actual del usuario `ubuntu`.
3. Agregar el rol de certificados TLS (Let's Encrypt) cuando exista un dominio.
