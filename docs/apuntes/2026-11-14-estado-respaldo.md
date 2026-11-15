# Estado del respaldo en JSON (14-nov)

Para que la administración vea en *Integraciones* si el respaldo nocturno llegó a Azure Blob sin
entrar a la VM, `acciones-ud-respaldo` deja `respaldos_estado`
(`/srv/acciones-ud/logs/respaldos/estado.json`, carpeta db15 que ms14 monta en solo lectura).

- Se escribe al terminar bien (`resultado: ok`, `etapa: fin`) y también al fallar (`trap` de
  salida): `resultado: error`, la `etapa` (`db01`, `db03`, `local`, `azure`, `retencion`), el
  último mensaje del log en `detalle` y `azure: error` si falló la subida.
- 0644 y carpeta 0755 aunque el script corre con `umask 077`: lo lee el usuario del contenedor de
  ms14. No contiene secretos (ni el SAS ni la llave).
- Escritura atómica (`.tmp` + `mv`).

Pruebas unitarias: el estado tras el respaldo local, el de Azure, el rechazo de subir en claro
(etapa `azure`, `azure: error`) y db01 sin bases (etapa `db01`). `make calidad` (sintaxis,
yamllint, ansible-lint, shellcheck y pruebas) sin errores.

Pendiente aparte: el SAS de escritura en Infisical todavía tiene `sip` de la VPS de OVH, así que
hoy el estado mostrará `azure: error` hasta regenerarlo con la IP de Azure.
