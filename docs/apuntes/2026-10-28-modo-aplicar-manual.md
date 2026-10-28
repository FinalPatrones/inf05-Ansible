# 28-oct-2026 · "Run workflow → aplicar" corría en modo de prueba

Rama: `fix/inf05/ci/modo-aplicar-manual` (desde `main`).

## Hallazgo

La ejecución manual 40634783165 (`modo=aplicar`, `etiquetas=secretos`) terminó con `changed=2`, pero en la VPS no cambió nada:
- `ms08.env` seguía sin `RESEND_API_KEY`, `NOTIFICACIONES_MODO` ni `TWILIO_WHATSAPP_FROM`;
- el contenedor `acciones-ud-ms08` seguía siendo el de las 03:54 UTC.

El log mostraba `MODO: true`. En `.github/workflows/ansible.yml`:

```
(dispatch && modo == 'aplicar') || (push && main) && 'aplicar' || 'prueba'
```

`&&` tiene prioridad sobre `||`. Con "Run workflow" el primer término es `true`, el resultado es el booleano `true` y no la cadena `'aplicar'`, y el paso agrega `--check`. Los `changed` del log eran simulados: en `--check` Ansible no escribe ni recrea.

**Consecuencia:** ninguna ejecución manual con `aplicar` ha aplicado cambios desde que existe el input. Solo el push a `main` aplicaba.

## Corrección

Paréntesis alrededor de las dos condiciones, antes de `&& 'aplicar' || 'prueba'`.

## Verificación

- Simulación de la semántica de `&&` y `||` de GitHub, que devuelven el operando:

  | Evento | Antes | Ahora |
  |---|---|---|
  | dispatch con `aplicar` | `true` (era el error) | `aplicar` |
  | dispatch con `prueba` | `prueba` | `prueba` |
  | push a `main` | `aplicar` | `aplicar` |
  | push a `dev` | `prueba` | `prueba` |
  | PR | `prueba` | `prueba` |

- yamllint `--strict` correcto.
- actionlint: sin errores en la expresión. Solo marca la etiqueta propia `acciones-ud` del runner, que ya existía.
