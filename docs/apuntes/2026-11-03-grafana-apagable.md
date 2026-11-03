# 2026-11-03 · Grafana se apaga y se prende con GRAFANA_ACTIVO

Rama: `feat/inf05/observabilidad/grafana-apagable`.

## Por qué

Aun con los topes medidos (PR #10), Grafana consume demasiados recursos para una VPS de 4 GB que comparte con los 14 ms#, las bases e Infisical. Hace falta poder apagarlo cuando nadie lo mira y prenderlo para una revisión o una demo, sin editar el repositorio.

## Decisión

- Variable **`GRAFANA_ACTIVO`** en Infisical `prod` `/compartidos`, con el mismo patrón que `DOCS_OCULTAR_EN_IP`. Va en `/compartidos` porque la leen dos roles (`nginx` y `observabilidad`) y esa carpeta ya la lee `infisical_compartidos` (tag `always`) una vez por ejecución. Valores: `false` apaga; `true` o sin definir, activo (comportamiento anterior).
- **Con `false`:**
  - inf06 sale del compose y `docker_compose_v2` con `remove_orphans: true` elimina el contenedor;
  - el rol `nginx` quita las `location` de `/grafana/` (y el *server* de la IP si tampoco hay documentación);
  - se saltan las tareas que necesitan Grafana: leer y aplicar su contraseña, sus archivos y la espera de Loki, que usaba el `wget` de inf06.
- **Se conserva:** el volumen db20 `grafana_data` (usuarios, contraseña, preferencias). db07, db18 e inf03 siguen recolectando: al prender Grafana se ve también lo que pasó mientras estuvo apagado.
- **Apagar o prender:** cambiar la variable en Infisical y correr el workflow (Run workflow → `aplicar`, etiquetas `nginx,observabilidad`).

## Verificación

- 4 pruebas nuevas en `tests/unitarias.yml`: con `false` no hay `/grafana/` y la documentación sigue; con `false` y la documentación oculta no queda *server* de la IP; con `true` o sin definir, la ruta existe. Unitarias ok=40, failed=0; sintaxis, `yamllint --strict` y `ansible-lint` (perfil *production*) sin hallazgos.
- Con contenedores reales en local (compose renderizado, `up --remove-orphans` como el rol):
  - con `false`: se elimina inf06, se conserva `grafana_data` y db07 no se recrea;
  - con `true` otra vez: inf06 vuelve sano y entra con la contraseña de antes (200).
