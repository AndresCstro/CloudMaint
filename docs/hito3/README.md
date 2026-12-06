
# Hito 3 — Infraestructura como Código y Reconciler Pattern

## 1. Objetivo

Desplegar CloudMaint en AWS mediante Terraform, utilizando
infraestructura modular, estado remoto y almacenamiento persistente.

Demostrar el Reconciler Pattern provocando una modificación manual
en AWS, detectándola y restaurando el estado deseado con Terraform.

## 2. Arquitectura

Proveedor: AWS
Región: eu-south-2 (Madrid)
Herramienta IaC: Terraform
Backend remoto: HCP Terraform
Workspace: cloudmaint-lab
Modo de ejecución: Local

Infraestructura:
- VPC: 10.20.0.0/16
- Subred pública: 10.20.1.0/24
- Subred privada: 10.20.2.0/24
- Internet Gateway y tablas de rutas
- Security Group con acceso restringido por IP al puerto 8082
- EC2 c7i-flex.large
- EBS gp3 de 10 GiB para datos
- Rol IAM para administración mediante Session Manager

## 3. Modularización

La infraestructura se divide en tres módulos:

- network: red, subredes, rutas y seguridad.
- compute: instancia EC2 y rol IAM.
- storage: volumen EBS y asociación con EC2.

Los módulos se integran desde el main.tf principal.

## 4. Aprovisionamiento

Comandos utilizados:

terraform init
terraform validate
terraform plan
terraform apply

Resultados:
- Primer despliegue: 12 recursos de red creados.
- Segundo despliegue: 6 recursos adicionales creados.
- Total: 18 recursos gestionados mediante Terraform.

## 5. Despliegue de CloudMaint

La instancia ejecuta seis contenedores mediante Docker Compose:

- asset-service
- incident-service
- asset-db (PostgreSQL)
- incident-db (PostgreSQL)
- redis
- nginx

Nginx actúa como proxy inverso para los dos microservicios.
Los puertos internos de bases de datos no se publican.

Las imágenes de los microservicios proceden de GHCR.

## 6. Persistencia

Se creó un volumen EBS gp3 de 10 GiB, formateado con XFS
y montado en /data/cloudmaint.

Se configuró el montaje mediante UUID en /etc/fstab.

Se registraron activos e incidencias y se reiniciaron los
contenedores con Docker Compose.

Resultado: los datos se conservaron después del reinicio.

## 7. Experimento de drift

Estado deseado:
Descripción de la regla TCP 8082:
"Acceso web autorizado a CloudMaint"

Modificación manual en AWS:
"DRIFT-MANUAL-HITO3"

Detección mediante terraform plan:

Plan: 0 to add, 1 to change, 0 to destroy.

Se ejecutó terraform apply para restaurar el estado deseado.

Una nueva ejecución de terraform plan confirmó que
la infraestructura coincidía con la configuración declarada.

La reconciliación se realiza explícitamente al ejecutar
Terraform, no automáticamente en segundo plano.

## 8. Seguridad

- Usuario IAM independiente de root.
- Administración de EC2 mediante Session Manager.
- Puerto SSH 22 no expuesto.
- Acceso al frontend restringido por IP.
- Bases de datos y Redis sin puertos públicos.
- Contraseñas almacenadas en un archivo .env excluido de Git.
- Estado remoto gestionado por HCP Terraform.
- Volúmenes EBS cifrados.


## 9. Destrucción de infraestructura

Una vez completadas las pruebas de funcionamiento,
persistencia y reconciliación, se procedió a retirar
la infraestructura aprovisionada en AWS.

Antes de la destrucción se realizaron las siguientes operaciones:

1. Detención de los contenedores mediante Docker Compose.
2. Desmontaje del volumen EBS de datos.
3. Comprobación del plan de destrucción con Terraform.

El comando utilizado fue:

```bash
terraform plan -destroy
```

Resultado:

```text
Plan: 0 to add, 0 to change, 18 to destroy.
```

Una vez verificado el plan, se ejecutó:

```bash
terraform destroy
```

La operación finalizó correctamente:

```text
Destroy complete! Resources: 18 destroyed.
```

De esta forma se eliminaron la instancia EC2, los
volúmenes EBS y los recursos de red e IAM gestionados
por Terraform.

El estado remoto permanece almacenado en HCP Terraform,
permitiendo conservar la configuración del workspace
sin mantener infraestructura desplegada.

Este procedimiento demuestra que Terraform permite
gestionar tanto el aprovisionamiento como la retirada
controlada de los recursos cloud.


## 10. Evidencias

Las capturas del despliegue, persistencia, drift,
reconciliación y destrucción se guardan en capturas/.
