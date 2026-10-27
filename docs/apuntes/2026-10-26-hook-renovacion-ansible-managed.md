# Hook de renovación de certbot: `ansible_managed` indefinida

**Fecha:** 26-oct-2026 · **Rama:** `fix/inf05/nginx/hook-renovacion`

## Hallazgo

La primera ejecución del workflow *Ansible* tras el merge del PR #5 (TLS) falló en `roles/nginx/tasks/tls.yml`, tarea *Recargar Nginx cada vez que se renueve el certificado*:

```
Error while resolving value for 'content': 'ansible_managed' is undefined
```

`ansible_managed` solo la define el módulo `template` al renderizar; en el `content` de `ansible.builtin.copy` no existe. Las pruebas unitarias no lo detectaron porque no entran al bloque que pide el certificado (requiere que el DNS apunte a la VPS).

## Corrección

Texto fijo `Administrado por Ansible` en lugar de `{{ ansible_managed }}` en el script del hook. Regla: `{{ ansible_managed }}` solo en plantillas `.j2`.

## Verificación

`make calidad` sin errores (sintaxis, yamllint, ansible-lint, unitarias). Pendiente: volver a ejecutar el workflow tras el merge.
