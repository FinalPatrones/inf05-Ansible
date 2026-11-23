# 2026-11-22 · Datos de identificación actualizados entre ms01 y ms05

ms01 publica `DatosIdentificacionActualizados` en `/critico` cuando el usuario edita sus datos de
identificación (S6-36). ms05 los actualiza en Alpaca y publica `CuentaBrokerActualizada` o
`ActualizacionBrokerRechazada`; ms01 consume la respuesta para actualizar el estado de sincronización.

- `inf02_consumidores.critico.ms05` suma `DatosIdentificacionActualizados` hacia `ms05.eventos`.
  `inf02_consumidores.critico.ms01` suma `CuentaBrokerActualizada` y `ActualizacionBrokerRechazada`
  hacia `ms01.eventos`. El exchange es `acciones.eventos` y cada clave de enrutamiento es el nombre
  exacto del evento. Los publicadores y el enlace de `DatosBrokerActualizados` se conservan.
- La tarea `rabbitmq.yml` envía las definiciones por la API de administración en cada corrida;
  los tres enlaces nuevos se crean al aplicar el playbook, sin modificar la plantilla.
- Debe aplicarse **ANTES de desplegar ms01 y ms05**, para que sus colas reciban los eventos nuevos.
