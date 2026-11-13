# 13-nov · Migración de la VPS de OVH a Azure

**Motivo:** la VPS de OVH (`51.161.102.40`, 3,7 GB de RAM) se quedó sin memoria dos veces al desplegar varios PR seguidos: cada CD construye su imagen en la misma máquina, y con el swap lleno dejó de responder (SSH, web y runner offline).

**Destino:** VM de Azure (suscripción Azure for Students) `acciones-ud-vps`:
- `Standard_B2as_v2`: 2 vCPU, 8 GB, disco StandardSSD de 128 GB;
- región `mexicocentral`, porque en `eastus` no había capacidad para ese tamaño;
- IP fija `172.195.105.49`, NSG con 22, 80 y 443;
- unos USD 60/mes más el disco.

**Pasos:**
1. VM creada con `az vm create`; se registraron los proveedores `Microsoft.Compute` y `Microsoft.Network`.
2. Roles `base`, `docker` y `runner` desde un equipo con `-e ansible_host=…`. El runner de la VM se llama `azure-acciones-ud`, con la etiqueta `acciones-ud`.
3. Este cambio de inventario. El workflow `Ansible` corre en el runner con `--connection=local`, y `ansible_host` es la IP pública que usan Nginx y la comprobación de DNS antes de pedir TLS. Con la IP vieja, certbot intentó validar el dominio contra OVH y falló.
4. CD de cada servicio para construir las imágenes en la VM.
5. Datos: copia directa desde OVH si vuelve, o restauración del último respaldo de Azure Blob (llave `age` privada).
6. Registros A de `accionesud.online` y `www` en OVH → `172.195.105.49`; con eso el rol `nginx` obtiene el certificado.
