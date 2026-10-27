# Backlog — inf05 Ansible

Tareas propias de este repositorio. Las globales y de interoperabilidad están en `ProyectoFinal/backlog.md`.

Estados: `[ ]` pendiente · `[~]` en curso · `[x]` hecho (con fecha).

## Hecho

- [x] 25-oct · Rol `secretos_servicios`: `msNN.env` desde Infisical (`SECRET_APP` compartido + `/msNN`) y recreación de los servicios afectados.
- [x] 25-oct · `Makefile` y workflow `calidad.yml` (yamllint + ansible-lint + pruebas) en los PR hacia `main`.
- [x] 26-oct · `DOMINIO_PUBLICO` desde Infisical en el `server_name` (rol `infisical_compartidos`).

## Pendiente

- [ ] Primera aplicación en la VPS tras el merge: revisar en el `--check` del PR qué servicios se recrean. Los Django dejarán de usar la clave aleatoria de `instalar.sh` (se cierran sesiones, que hoy no existen).
- [ ] Registrar llaves SSH del equipo y desactivar el acceso por contraseña (recomendación 2 del README).
- [~] TLS con Let's Encrypt para `accionesud.online` (rol `nginx`, 26-oct). El DNS ya apunta a la VPS; la primera ejecución falló en el hook de renovación (`ansible_managed` en `copy`). Falta: merge de `fix/inf05/nginx/hook-renovacion` y volver a ejecutar el workflow.
- [ ] db02 (réplica) y respaldos de db01/db03 hacia db16.
- [ ] Reutilizar el inicio de sesión de Infisical entre `bases_datos` y `secretos_servicios` (hoy cada rol inicia su propia sesión).
