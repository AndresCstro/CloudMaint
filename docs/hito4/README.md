# Hito 4 — Despliegue continuo, auditoría Terraform y seguridad

**Proyecto:** CloudMaint  
**Asignatura:** Cloud Computing — Universidad de Granada  
**Fecha de validación:** 29/12/2026  
**Repositorio:** https://github.com/AndresCstro/CloudMaint  
**Pull Request de implementación:** [#19](https://github.com/AndresCstro/CloudMaint/pull/19)

## 1. Objetivo

Implementar un proceso de **Continuous Deployment (CD)** que, tras superar la integración continua (CI) de la rama `main`, publique y despliegue una versión concreta de CloudMaint en AWS. Antes de realizar cambios en los contenedores, el pipeline debe comprobar que la infraestructura coincide con su configuración declarativa de Terraform y **bloquear el despliegue si detecta cambios pendientes**.

La solución utiliza GitHub Actions, GitHub Container Registry (GHCR), Terraform, AWS IAM con OpenID Connect (OIDC), AWS Systems Manager (SSM), EC2 y Docker Compose.

## 2. Arquitectura y entorno

- **Región:** AWS `eu-south-2` (España).
- **Infraestructura como Código:** Terraform modular (`network`, `compute`, `storage`), con estado remoto en HCP Terraform, organización `cloudmaint-ugr`, workspace `cloudmaint-lab`.
- **Cómputo:** EC2 Amazon Linux 2023, tipo `c7i-flex.large`, disco raíz cifrado de 20 GiB.
- **Datos persistentes:** volumen EBS `gp3` cifrado de 10 GiB, sistema XFS, montado en `/data/cloudmaint` mediante UUID en `/etc/fstab`.
- **Red:** VPC `10.20.0.0/16`, subred pública `10.20.1.0/24`, subred privada `10.20.2.0/24`, Internet Gateway y tablas de rutas.
- **Acceso:** Security Group con TCP/8082 restringido a la IP cliente `/32`; no se publica SSH/22.
- **Servicios:** `asset-service`, `incident-service`, `asset-db` (PostgreSQL), `incident-db` (PostgreSQL), `redis` y `nginx`.
- **Administración:** Session Manager, sin acceso SSH público.

El despliegue de laboratorio está accesible por HTTP en el puerto 8082 con acceso limitado por IP. **No se considera preparado para producción ni para tratar datos personales reales sin incorporar HTTPS/TLS, gestión operativa de secretos y el resto de medidas que determine el análisis de riesgos.**

## 3. Flujo de CI/CD

```text
Push a main
    |
    v
CloudMaint CI (.github/workflows/ci.yml)
    |-- Lint y Dockerfiles
    |-- Pruebas Asset Service
    |-- Pruebas Incident Service
    `-- Compilación y publicación de imágenes GHCR
                  |
                  v
CloudMaint CD (.github/workflows/cd.yml)
    |-- Verificar CI correcta, origen push y commit SHA
    |-- Asumir rol de auditoría con OIDC
    |-- terraform init + terraform plan -detailed-exitcode
    |       |-- 0: continuar
    |       |-- 1: error de auditoría; bloquear
    |       `-- 2: cambios pendientes; bloquear
    `-- Asumir rol de despliegue con OIDC
            |-- Identificar una única EC2 en ejecución
            |-- Comprobar agente SSM Online
            `-- Ejecutar despliegue remoto mediante AWS-RunShellScript
                    |-- Actualizar repositorio al SHA verificado
                    |-- Obtener imágenes GHCR etiquetadas por SHA
                    |-- Recrear microservicios y Nginx
                    `-- Verificar /api/assets y /api/incidents
```

El workflow CD se dispara por `workflow_run` únicamente cuando ha terminado `CloudMaint CI` para la rama `main`, el evento de origen ha sido `push`, y la CI ha concluido correctamente. Se utiliza el SHA exacto de la ejecución de CI, evitando desplegar por accidente otro commit.

## 4. Versionado de imágenes y estrategia de actualización

En `compose.aws.yaml`, ambos microservicios utilizan etiquetas inmutables **por convención de publicación**:

```yaml
image: ghcr.io/andrescstro/cloudmaint-asset-service:sha-${CLOUDMAINT_IMAGE_SHA:?Debes indicar CLOUDMAINT_IMAGE_SHA}
image: ghcr.io/andrescstro/cloudmaint-incident-service:sha-${CLOUDMAINT_IMAGE_SHA:?Debes indicar CLOUDMAINT_IMAGE_SHA}
```

La referencia `sha-<commit>` permite identificar la versión deseada sin depender de la etiqueta mutable `latest`. No equivale al digest OCI de la imagen: la integridad y la no sobrescritura del tag dependen también de la política de publicación de GHCR.

El script [`deploy/aws/deploy.sh`](../../deploy/aws/deploy.sh):

1. Valida el argumento SHA (40 caracteres hexadecimales).
2. Comprueba que existen `.env` y el montaje persistente `/data/cloudmaint`.
3. Valida la configuración Docker Compose y descarga previamente las dos imágenes.
4. Recrea **secuencialmente** `asset-service`, `incident-service` y `nginx`, sin reiniciar PostgreSQL ni Redis.
5. Comprueba mediante HTTP los endpoints `/api/assets` y `/api/incidents`.
6. Devuelve error si falla la comprobación de salud.

**Limitación:** se emplea sustitución secuencial de contenedores, no un rolling update con réplicas ni un despliegue sin interrupción garantizada. El script comprueba disponibilidad final, pero no incorpora rollback automático.

## 5. Seguridad de accesos y secretos

- **OIDC:** GitHub Actions asume roles de AWS mediante credenciales temporales, sin guardar claves de acceso AWS de larga duración en el repositorio.
- **Separación de funciones:** `CloudMaint-GitHubActions-Audit` para la lectura del estado de infraestructura; `CloudMaint-GitHubActions-Deploy` para consultar la EC2 y emitir comandos SSM.
- **Mínimo privilegio:** el permiso de ejecución SSM se limita al documento `AWS-RunShellScript` y a instancias de laboratorio etiquetadas `Project=CloudMaint` y `Environment=lab`. El rol auditor utiliza acciones de consulta necesarias para que Terraform pueda refrescar su estado.
- **Variables de GitHub:** `AWS_ROLE_ARN`, `AWS_DEPLOY_ROLE_ARN` y `ALLOWED_CLIENT_CIDR`.
- **Secreto de GitHub:** `HCP_TERRAFORM_TOKEN`, utilizado por la auditoría Terraform.
- **Credenciales de bases de datos:** dos contraseñas aleatorias independientes, almacenadas en `/opt/cloudmaint/.env` con propietario `root:root` y permisos `600`; el archivo está excluido mediante `.gitignore`.
- **Almacenamiento:** volúmenes EBS cifrados. Las bases de datos y Redis no exponen puertos públicos.
- **Administración:** AWS Systems Manager sustituye el acceso SSH/22.

El documento `AWS-RunShellScript` ejecuta acciones privilegiadas en EC2: la política de despliegue, las condiciones del disparador y la protección de la rama `main` son controles relevantes que deben mantenerse.

## 6. Auditoría Terraform y Reconciler Pattern

La auditoría se ejecuta mediante:

```bash
terraform init -input=false
terraform plan -detailed-exitcode -input=false
```

La interpretación de los códigos es:

| Código de Terraform | Interpretación | Comportamiento del workflow |
|---|---|---|
| `0` | No hay cambios | Autoriza continuar |
| `1` | Error de ejecución | Termina con error |
| `2` | Terraform propone cambios | Termina con error y bloquea el despliegue |

Cuando Terraform devuelve `2`, el script ejecuta expresamente `exit 1`, por lo que GitHub Actions muestra **“Process completed with exit code 1”**. Esto es **intencionado**: el código 2 pertenece al proceso Terraform, mientras que el 1 corresponde al resultado final del trabajo de auditoría.

La auditoría implementa la fase de **detección y bloqueo** del patrón reconciliador. No aplica cambios ni restaura automáticamente la infraestructura; cualquier corrección requiere una acción explícita.

Se ha configurado `lifecycle { ignore_changes = [user_data] }` en la instancia EC2 para no alterar una instancia existente por cambios del script de inicialización. Esto facilita el laboratorio, pero implica que ese atributo queda excluido de la detección de cambios futuros de Terraform sobre la instancia existente.

## 7. Pruebas realizadas y resultados

### 7.1. Despliegue inicial y persistencia

- EC2 arrancada con Docker y Docker Compose v5.6.0.
- Volumen EBS XFS montado correctamente en `/data/cloudmaint` tras detener y volver a arrancar la instancia.
- Directorios persistentes: `postgres-assets`, `postgres-incidents` y `redis`.
- Seis contenedores iniciados; PostgreSQL y Redis en estado `healthy`.
- Ambas API devuelven `HTTP 200` a través de Nginx.

### 7.2. Despliegue manual del mismo procedimiento

Se ejecutó `deploy/aws/deploy.sh` con una etiqueta GHCR basada en el SHA de `main`. El script descargó las imágenes, sustituyó ambos microservicios y Nginx, y terminó con:

```text
CloudMaint deployment completed successfully.
```

### 7.3. Despliegue automático exitoso

Tras integrar el PR [#19](https://github.com/AndresCstro/CloudMaint/pull/19) en `main`, la CI pasó sus cuatro comprobaciones y el CD ejecutó correctamente los tres trabajos:

1. `Verify CI and release commit`.
2. `Audit Terraform infrastructure`.
3. `Deploy CloudMaint to AWS`.

Versión comprobada en EC2:

```text
ec18b4d3a23e42d15d019ddef52d92477d3ec59b
```

Las imágenes `cloudmaint-asset-service` y `cloudmaint-incident-service` mostraron esa misma etiqueta `sha-ec18b4d3a23e42d15d019ddef52d92477d3ec59b`; las consultas a `/api/assets` y `/api/incidents` devolvieron `HTTP 200`. Las bases de datos y Redis permanecieron activos durante la sustitución de los microservicios.

### 7.4. Prueba de drift y bloqueo

Se añadió temporalmente al Security Group la etiqueta no declarada `DriftDemo=Hito4`:

```bash
aws ec2 create-tags --resources <security-group-id> --tags Key=DriftDemo,Value=Hito4
```

La repetición de `CloudMaint CD` detectó:

```text
Plan: 0 to add, 1 to change, 0 to destroy.
Infrastructure changes detected. Deployment blocked.
Process completed with exit code 1.
```

La auditoría terminó en rojo y el trabajo `Deploy CloudMaint to AWS` quedó **omitido** (`Skipped`), demostrando el bloqueo preventivo.

### 7.5. Restauración y recuperación

Se eliminó la etiqueta de prueba con `aws ec2 delete-tags`. Una nueva auditoría local obtuvo:

```text
No changes. Your infrastructure matches the configuration.
```

El CD se repitió y los tres trabajos terminaron correctamente. La ejecución de recuperación mostró estado `Success` y duración global de **1 min 30 s**.

## 8. Consideraciones sobre RGPD

La solución de laboratorio se despliega en la región de AWS `eu-south-2` (España), utiliza cifrado de los volúmenes EBS, acceso restringido por IP y separación de roles IAM. Son medidas técnicas relevantes, pero **estar en una región de la UE no demuestra por sí solo el cumplimiento del RGPD**.

En un uso con datos personales reales sería necesario, según los tratamientos y riesgos concretos: identificar al responsable y al encargado, verificar el acuerdo de tratamiento con el proveedor, revisar subencargados y posibles transferencias internacionales, aplicar minimización y plazos de conservación, habilitar TLS, gestionar secretos, copias de seguridad y borrado seguro, y documentar las medidas organizativas y las respuestas a incidentes. Estas obligaciones deben evaluarse antes del uso productivo.

Fuentes oficiales:

- [Comisión Europea — Principios del RGPD](https://commission.europa.eu/law/law-topic/data-protection/information-business-and-organisations/principles-gdpr_en).
- [AEPD — Medidas para cumplir la normativa de protección de datos](https://www.aepd.es/preguntas-frecuentes/2-tus-obligaciones-como-responsable-del-tratamiento/3-que-obligaciones-establece-el-rgpd-para-los-responsables/FAQ-0219-que-medidas-tengo-que-adoptar-para-cumplir-con-la-normativa).
- [AEPD — Guía para clientes que contraten servicios de cloud computing](https://www.aepd.es/guias/guia-cloud-clientes.pdf).

## 9. Reproducibilidad y operación

La instalación base de EC2 se declara en `infra/terraform/modules/compute/main.tf`: instalación de Docker, Git, cURL, Docker Compose v5.6.0 y creación de `/opt/cloudmaint`.

La **primera preparación** del entorno incluye, además, tareas operativas realizadas de forma controlada: formatear el volumen de datos cuando está vacío, configurar su montaje persistente mediante UUID, clonar el repositorio en `/opt/cloudmaint` y generar `.env` sin incluir contraseñas en Git. Una vez realizada esa preparación, las **actualizaciones posteriores** se realizan mediante el CD automáticamente.

Para realizar la auditoría desde Windows:

```cmd
set "AWS_PROFILE=cloudmaint-dev"
set "TF_VAR_allowed_client_cidr=<IPv4-del-cliente>/32"
terraform -chdir=infra/terraform plan -detailed-exitcode -input=false
```

La IP pública asignada a EC2 puede cambiar al detenerla y volverla a iniciar; si únicamente cambia una salida del estado, se utilizó `terraform apply -refresh-only` para actualizar esa información, sin modificar recursos reales.

**Coste y limpieza:** mientras EC2 permanece encendida se consumen recursos AWS. Detenerla conserva los discos, aunque EBS puede seguir generando cargos. Antes de destruir la infraestructura con Terraform debe comprobarse si existe información que deba conservarse y disponer de las copias necesarias; la destrucción puede eliminar los volúmenes y sus datos.

## 10. Evidencias gráficas

Las capturas se incorporarán en `docs/hito4/capturas/` con nombres descriptivos:

| Archivo propuesto | Evidencia |
|---|---|
| `01-ci-main-ok.png` | Cuatro trabajos CI completados en verde |
| `02-cd-success.png` | Primer CD con verificación, auditoría y despliegue correctos |
| `03-ec2-sha-http200.png` | SHA desplegado, imágenes de contenedores y ambas API HTTP 200 |
| `04-drift-blocked.png` | Auditoría en rojo, cambio de etiqueta detectado y despliegue omitido |
| `05-cd-recovered.png` | Tres trabajos en verde después de eliminar el drift |
| `06-oidc-aws-success.png` | Autenticación OIDC de GitHub Actions con AWS verificada correctamente |

Las seis evidencias se encuentran incorporadas en docs/hito4/capturas/. No incluyen credenciales, tokens ni contenido del archivo .env.

## 11. Conclusiones

Se ha validado el circuito **CI → GHCR → auditoría Terraform → CD por SSM → EC2** utilizando imágenes asociadas a un commit específico, credenciales temporales OIDC y comprobaciones HTTP posteriores al despliegue.

El experimento de drift demuestra que el CD impide actualizar la aplicación cuando Terraform detecta diferencias con la configuración declarada. Tras restaurar el estado deseado, el despliegue vuelve a completarse correctamente. La solución es adecuada como **demostración académica**, con las limitaciones operativas y de seguridad indicadas para un eventual entorno productivo.
