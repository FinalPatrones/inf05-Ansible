# 25-oct-2026 · Secretos de los servicios desde Infisical

Rama: `feat/inf05/secretos/servicios-desde-infisical`.

## Contexto

Hasta hoy solo `/bases-datos` de Infisical llegaba a la VPS (rol `bases_datos` → `msNN.datos.env`). Los `msNN.env` los creaba una sola vez `inf04-Despliegue/scripts/instalar.sh` con claves aleatorias de Django y Rails, y lo demás se editaba a mano. Nada leía `/ms05` (Alpaca) ni `/ms08` (Twilio).

## Decisiones

1. **Un solo entorno:** el proyecto *DesarrolloAccionesUd* usa solo Production (`prod`) porque hay un único servidor.
2. **`SECRET_APP` es el secreto de todas las aplicaciones** (pedido del equipo). Vive en `prod` `/compartidos`. Cada servicio lo recibe como `SECRET_APP` y además con el nombre que espera su framework: `DJANGO_SECRET_KEY` (ms02, ms05, ms09, ms10, ms12), `SECRET_KEY_BASE` (ms11) y `MS01_MFA_PIMIENTA` (ms01, pimienta del HMAC del código MFA). Costo aceptado: si se filtra, se filtra para todos, y rotarlo invalida a la vez sesiones, cookies firmadas y códigos MFA pendientes.
3. **No sirve para firmar JWT:** ms01 firma con RSA (`MS01_JWT_LLAVE_PRIVADA`), que es un par de llaves y no puede salir de `SECRET_APP`.
4. **Rol nuevo `secretos_servicios`** (etiqueta `secretos`) en vez de ampliar `bases_datos`: este último crea y sube contraseñas; el nuevo solo lee. Comparten proyecto, entorno e identidad, que se movieron a `inventory/group_vars/vps.yml`.
5. **Infisical manda:** `msNN.env` se regenera completo en cada ejecución. Precedencia: lo de `/msNN` > copia del alias > `/compartidos`.
6. **Comillas simples en el env_file:** Compose no interpola `$` dentro de comillas simples. Por eso se rechazan valores con comillas simples o saltos de línea (un PEM va con `\n` escapados, como ya lee ms01).
7. **Recreación selectiva:** solo los servicios cuyo archivo cambió y que tienen imagen `acciones-ud/msNN:latest`.
8. **`INFISICAL_TOKEN` opcional** para ejecutar a mano o probar sin la identidad de máquina.
9. **Calidad:** dos linters (`yamllint` con `.yamllint` alineado al perfil *production*, y `ansible-lint`) más `--syntax-check`, en un `Makefile` y en `.github/workflows/calidad.yml` (servidores de GitHub, PR hacia `main`). Antes el workflow solo hacía `--syntax-check`.
10. **Pruebas:** `tests/unitarias.yml` (agrupación, alias, precedencia, escritura, permisos 0600, idempotencia, rechazo de comillas, falta de `SECRET_APP`) sin red ni Docker; `tests/integracion_infisical.yml` contra Infisical real en una carpeta temporal. Postman no aplica a un rol de Ansible; la integración equivalente es ese playbook.

## Hallazgos y correcciones durante la implementación

- La identidad de máquina "Server" tiene rol `member` en el proyecto: ya puede leer `/compartidos` y `/msNN`, no hubo que cambiar permisos.
- Una carpeta inexistente responde 404 en la API v4; el rol lo acepta como "sin secretos propios".
- `ansible.cfg` activa `become`: las pruebas declaran `become: false`.
- En un bloque `>-` de YAML, `split('\n')` de Jinja recibe la barra literal y no parte el texto; se usa `.splitlines()`.
- `vars_files` tiene prioridad sobre `vars` del play: el usuario de prueba se pasa en `include_role`.
- Se verificó que la salida de la integración no contiene ningún valor secreto (comparación contra los valores de Infisical, sin mostrarlos).

## Verificación

- `make calidad`: sintaxis OK · yamllint `--strict` sin errores · ansible-lint *production* 0 fallos/0 avisos (49 archivos) · pruebas unitarias: 0 fallos, 2 fallos esperados capturados por `rescue`.
- `make integracion` contra Infisical (`prod`): ms01 `MS01_MFA_PIMIENTA, SECRET_APP` · ms03 `SECRET_APP` · ms05 `ALPACA_*` (4), `DJANGO_SECRET_KEY`, `SECRET_APP` · ms08 `SECRET_APP, TWILIO_*` (2) · ms11 `SECRET_APP, SECRET_KEY_BASE`.
- No se ejecutó contra la VPS: se aplicará con el workflow al hacer merge a `main` (en el PR, el workflow de Ansible corre en modo `--check`).

## 26-oct-2026 · Dominio desde Infisical

- **`DOMINIO_PUBLICO`** (Infisical `prod` `/compartidos`, hoy `51.161.102.40`) es la variable del dominio pedida por el equipo mientras se autoriza el dominio real.
- Rol nuevo **`infisical_compartidos`** (tag `always`), antes de `nginx`: inicia sesión una vez y expone `infisical_compartidos` e `infisical_sesion_token`. `secretos_servicios` reutiliza la sesión. Necesario porque `nginx` corre antes que `secretos_servicios`.
- El rol `nginx` pone `server_name <DOMINIO_PUBLICO> _;` (sin valor: `server_name _;`). `instalar.sh` de inf04 solo busca `server_name _;` cuando falta el include, que este template ya trae, así que no choca.
- `infisical_token`, `infisical_ruta_compartidos` pasan a `group_vars`.
- Pruebas unitarias nuevas del template de Nginx (con y sin dominio). `make calidad` e integración contra Infisical: OK.
