# CloudMaint

**Plataforma Cloud-Native para la gestión inteligente de incidencias y mantenimiento de instalaciones técnicas**

Proyecto desarrollado para la asignatura **Cloud Computing: Fundamentos e Infraestructuras** del Máster Universitario en Ingeniería Informática de la **Universidad de Granada (UGR)**.

Repositorio: [AndresCstro/CloudMaint](https://github.com/AndresCstro/CloudMaint).

---

## 1. Descripción del dominio

CloudMaint es una aplicación orientada a organizaciones que gestionan instalaciones y activos técnicos, como instalaciones eléctricas, climatización, protección contra incendios, instalaciones fotovoltaicas, sistemas de bombeo o equipamiento industrial.

El sistema pretende mejorar la gestión de incidencias de mantenimiento evitando que su prioridad dependa exclusivamente del orden de llegada o de una valoración subjetiva.

CloudMaint diferencia dos conceptos:

- **Criticidad del activo:** importancia del activo para la organización, definida al registrarlo.
- **Gravedad de la incidencia:** grado de afectación provocado por una avería concreta, calculado automáticamente.

La lógica principal es:

```text
Criticidad del activo
        +
Gravedad de la incidencia
        ↓
Prioridad de intervención
        ↓
SLA
        ↓
Fecha límite
        ↓
Evaluación del cumplimiento
```

El **SLA (Service Level Agreement)** establece el tiempo máximo previsto para resolver una incidencia. Al resolverla, CloudMaint compara la fecha efectiva de resolución con la fecha límite y determina si se ha cumplido.

---

## 2. Estado actual del proyecto

Se han completado los **Hitos 2 y 3**:

| Hito | Trabajo realizado | Estado |
|---|---|---|
| Hito 2 | Microservicios, Docker, Docker Compose, pruebas, integración continua y publicación en GHCR | Completado |
| Hito 3 | Infraestructura AWS con Terraform, estado remoto, despliegue, persistencia, reconciliación y destrucción | Completado |

La aplicación dispone de dos microservicios independientes:

- `asset-service`, responsable de gestionar activos técnicos.
- `incident-service`, responsable de gestionar incidencias, prioridades y SLA.

El sistema permite registrar, consultar y modificar activos; crear incidencias; calcular su gravedad, prioridad y SLA; actualizar su estado; y comprobar el cumplimiento del plazo de resolución. Incorpora una interfaz web auxiliar para realizar estas operaciones.

En el Hito 3 se desplegó y probó CloudMaint en **AWS, región `eu-south-2` (Madrid)**, mediante una instancia EC2 y almacenamiento EBS. Después de verificar el funcionamiento y el *Reconciler Pattern*, se ejecutó **`terraform destroy`**, eliminando los 18 recursos gestionados. **Actualmente no existe un entorno AWS activo de esta práctica**; permanecen el código y las evidencias del despliegue.

Para consultar el trabajo completo: [Documentación del Hito 3](docs/hito3/README.md).

---

## 3. Arquitectura de la aplicación

CloudMaint utiliza una arquitectura basada en dos microservicios con responsabilidades independientes. Cada servicio gestiona su propia base de datos PostgreSQL. `incident-service` consulta `asset-service` mediante REST para obtener la criticidad del activo asociado a una incidencia.

```mermaid
flowchart TB
    U[Navegador / cliente]
    IS[Incident Service :8082]
    AS[Asset Service :8081]
    ADB[(PostgreSQL: assetdb)]
    IDB[(PostgreSQL: incidentdb)]
    R[(Redis)]

    U -->|HTTP / JSON| IS
    U -->|HTTP / JSON| AS
    IS -->|REST / JSON| AS
    AS --> ADB
    IS --> IDB
    IS -.->|Infraestructura disponible| R
```

### Asset Service

Funciones principales:

- Registrar activos técnicos.
- Consultar el listado y los detalles de un activo.
- Modificar sus datos.
- Mantener su tipo, ubicación, estado y criticidad.
- Proporcionar información a otros servicios mediante REST.

### Incident Service

Funciones principales:

- Registrar incidencias asociadas a activos existentes.
- Consultar la criticidad del activo desde `asset-service`.
- Calcular la gravedad y la prioridad de intervención.
- Asignar un SLA y calcular la fecha límite.
- Gestionar los cambios de estado.
- Registrar la fecha de resolución.
- Evaluar automáticamente el cumplimiento del SLA.

### Persistencia y comunicación

Cada microservicio utiliza su propia base de datos:

```text
Asset Service
    └── assetdb (PostgreSQL)

Incident Service
    └── incidentdb (PostgreSQL)
```

Un microservicio no accede directamente a las tablas del otro. La comunicación entre ambos se realiza mediante APIs REST.

El entorno incorpora **Redis** como infraestructura disponible para futuras optimizaciones; **no se presenta como un mecanismo de caché funcional ya implementado**.

---

## 4. Lógica de negocio

### Gravedad de la incidencia

Se calcula automáticamente combinando:

- Impacto sobre el servicio.
- Impacto sobre la seguridad.
- Existencia de una solución temporal.

Los niveles son `LOW`, `MEDIUM`, `HIGH` y `CRITICAL`.

### Prioridad

La prioridad depende conjuntamente de la gravedad de la incidencia y de la criticidad del activo:

```text
Severity + Criticality → Priority
```

Los niveles de prioridad también son `LOW`, `MEDIUM`, `HIGH` y `CRITICAL`.

### SLA

| Prioridad | SLA asignado |
|---|---:|
| `LOW` | 72 horas |
| `MEDIUM` | 24 horas |
| `HIGH` | 8 horas |
| `CRITICAL` | 2 horas |

La fecha límite se calcula automáticamente a partir de la fecha de creación de la incidencia.

### Ciclo de vida

```text
OPEN → IN_PROGRESS → RESOLVED → CLOSED
```

Cuando una incidencia pasa a `RESOLVED`, el sistema registra `resolvedAt` y evalúa su cumplimiento:

```text
resolvedAt <= deadline → WITHIN_SLA
resolvedAt > deadline  → BREACHED
```

El estado del SLA lo determina CloudMaint, no el cliente que realiza la petición.

---

## 5. API REST

En el **entorno local**, los microservicios se exponen en los puertos `8081` y `8082`. En el despliegue de AWS se utilizó Nginx como proxy inverso, con un único punto de entrada en el puerto `8082` y rutas `/api/assets` y `/api/incidents`.

### Asset Service

URL local: `http://localhost:8081`.

| Método | Endpoint | Descripción |
|---|---|---|
| `POST` | `/api/assets` | Registrar un activo |
| `GET` | `/api/assets` | Consultar todos los activos |
| `GET` | `/api/assets/{id}` | Consultar un activo |
| `PUT` | `/api/assets/{id}` | Modificar un activo |

Ejemplo de creación:

```http
POST /api/assets
Content-Type: application/json
```

```json
{
  "name": "Cuadro General BT",
  "type": "ELECTRICAL",
  "location": "Sala eléctrica principal",
  "criticality": "HIGH"
}
```

Respuesta orientativa:

```json
{
  "id": 1,
  "name": "Cuadro General BT",
  "type": "ELECTRICAL",
  "location": "Sala eléctrica principal",
  "criticality": "HIGH",
  "status": "ACTIVE"
}
```

El identificador se genera automáticamente y el estado inicial es `ACTIVE`.

La actualización mediante `PUT` utiliza el DTO `UpdateAssetRequest`, que evita modificar campos como el identificador o el estado. La consulta de un activo inexistente devuelve `404 Not Found`.

### Incident Service

URL local: `http://localhost:8082`.

| Método | Endpoint | Descripción |
|---|---|---|
| `POST` | `/api/incidents` | Registrar una incidencia |
| `GET` | `/api/incidents` | Consultar todas las incidencias |
| `GET` | `/api/incidents/{id}` | Consultar una incidencia |
| `PATCH` | `/api/incidents/{id}/status` | Modificar su estado |

Ejemplo de creación:

```http
POST /api/incidents
Content-Type: application/json
```

```json
{
  "assetId": 1,
  "description": "Disparo recurrente del interruptor general",
  "serviceImpact": "DEGRADED",
  "safetyImpact": "POTENTIAL",
  "workaround": "PARTIAL"
}
```

La respuesta incluye los resultados calculados por el sistema: `severity`, `priority`, `slaHours`, `deadline` y `status`, entre otros campos.

Para actualizar una incidencia:

```http
PATCH /api/incidents/1/status
Content-Type: application/json
```

```json
{
  "status": "RESOLVED"
}
```

En la transición a `RESOLVED` se registra la fecha de resolución y se determina el cumplimiento del SLA.

---

## 6. Contenerización

Cada microservicio dispone de su propio `Dockerfile` y utiliza una construcción **multi-stage**:

1. Etapa de compilación con Java 21 JDK y Maven.
2. Etapa de ejecución con Java 21 JRE.

Características principales:

- Imágenes basadas en Alpine.
- Separación entre compilación y ejecución.
- Reutilización de caché de dependencias Maven.
- Ejecución mediante un usuario sin privilegios (`UID 10001`).
- Exposición del puerto de cada aplicación: `8081` y `8082`.

Las imágenes construidas por GitHub Actions se publican en GitHub Container Registry (GHCR):

```text
ghcr.io/andrescstro/cloudmaint-asset-service:latest
ghcr.io/andrescstro/cloudmaint-incident-service:latest
```

---

## 7. Entorno local con Docker Compose

El archivo [`compose.yaml`](compose.yaml) permite arrancar el entorno local completo con **cinco contenedores**:

```text
asset-service
asset-db
incident-service
incident-db
redis
```

La configuración incorpora las redes Docker `asset-net`, `incident-net` y `service-net`, además de volúmenes persistentes para PostgreSQL y Redis.

El repositorio incluye [`.env.example`](.env.example) como plantilla de variables de entorno. El archivo real `.env` se excluye de Git mediante `.gitignore`.

---

## 8. Ejecución local

### Clonar el repositorio

```bash
git clone https://github.com/AndresCstro/CloudMaint.git
cd CloudMaint
```

### Crear la configuración local

En Windows (CMD):

```cmd
copy .env.example .env
```

En Linux/macOS:

```bash
cp .env.example .env
```

Revisar las variables de bases de datos del archivo `.env` antes de iniciar el entorno.

### Arrancar y comprobar

```bash
docker compose up --build -d
docker compose ps
```

Accesos locales:

- Interfaz web: `http://localhost:8082/`.
- API de activos: `http://localhost:8081/api/assets`.
- API de incidencias: `http://localhost:8082/api/incidents`.

### Detener

```bash
docker compose down
```

El comando conserva los volúmenes persistentes. Para eliminar también los datos del entorno local:

```bash
docker compose down -v
```

---

## 9. Interfaz web auxiliar

Se ha desarrollado una interfaz con **HTML, CSS y JavaScript** para facilitar la demostración del funcionamiento de CloudMaint.

Permite visualizar y registrar activos; visualizar y registrar incidencias; consultar la gravedad, prioridad y SLA; cambiar estados; y observar el cumplimiento de los plazos.

En local, la interfaz se sirve desde los recursos estáticos de `incident-service`, disponibles en `http://localhost:8082/`. El acceso a `asset-service` se configura mediante CORS para ese origen local.

Para AWS se preparó una copia de la interfaz en [`deploy/aws/web/`](deploy/aws/web/) que utiliza rutas relativas (`/api/assets` y `/api/incidents`). Nginx redirige cada ruta al microservicio correspondiente, de modo que no es necesario exponer el puerto `8081` al navegador.

> La interfaz web ha sido generada con ayuda de inteligencia artificial mediante GPT-5.6 Sol. Se ha incluido únicamente como apoyo visual para facilitar la presentación de la práctica, ya que el desarrollo frontend no constituye el objetivo principal del proyecto.

---

## 10. Pruebas automatizadas

### Asset Service

Se verifican, entre otros comportamientos:

- Creación y consulta de activos.
- Búsqueda por identificador.
- Tratamiento de activos inexistentes.
- Actualización de los datos de un activo.

En Windows:

```cmd
cd asset-service
mvnw.cmd test
```

En Linux/macOS:

```bash
cd asset-service
./mvnw test
```

### Incident Service

Se comprueban, entre otros casos:

- Cálculo de gravedad y prioridad.
- Asignación de SLA.
- Actualización del estado.
- Registro de la fecha de resolución.
- Cumplimiento e incumplimiento del SLA.

En Windows:

```cmd
cd incident-service
mvnw.cmd test
```

En Linux/macOS:

```bash
cd incident-service
./mvnw test
```

---

## 11. Integración continua y publicación de imágenes

El pipeline se define en [`.github/workflows/ci.yml`](.github/workflows/ci.yml) y se ejecuta en eventos `push` a `main` y `pull_request` hacia `main`.

Incluye:

1. Análisis de código Java mediante Checkstyle.
2. Análisis de los Dockerfiles mediante Hadolint.
3. Validación de `compose.yaml`.
4. Pruebas automatizadas de ambos microservicios con sus dependencias.
5. Construcción de imágenes Docker.
6. Publicación de las imágenes en GHCR **únicamente tras un `push` válido a `main`**.

En Pull Requests se construyen las imágenes para validación, pero no se publican en el registro.

Las imágenes disponen de la etiqueta `latest` y etiquetas vinculadas al SHA del commit.

---

## 12. Justificación Cloud según NIST SP 800-145

### Autoservicio bajo demanda

Terraform permite definir y aprovisionar infraestructura en AWS mediante comandos y configuración declarativa, sin realizar manualmente la creación de cada recurso.

### Acceso amplio a la red

Las funcionalidades se exponen mediante APIs REST. Durante la prueba en AWS, Nginx ofreció un punto de entrada HTTP en el puerto `8082`, limitado por un Security Group a una dirección IPv4 autorizada. El despliegue de laboratorio **no incluía TLS ni autenticación de usuarios finales**.

### Agrupación común de recursos

AWS proporciona recursos de red, cómputo y almacenamiento sobre su infraestructura compartida. Los contenedores de CloudMaint utilizan la capacidad asignada a la instancia EC2.

### Elasticidad rápida

La arquitectura basada en microservicios facilita una futura evolución hacia el escalado diferenciado. **El despliegue del Hito 3 utilizó una sola instancia EC2 y no implementó autoescalado**, por lo que la elasticidad automática queda como mejora futura.

### Servicio medido

AWS permite observar el consumo de recursos de cómputo, almacenamiento y tráfico. En el Hito 3 se destruyó la infraestructura al finalizar las pruebas para evitar mantener recursos activos innecesariamente.

---

## 13. Actores según NIST SP 500-292

### Cloud Consumer

La empresa u organización que utiliza CloudMaint para gestionar activos e incidencias. La adopción de infraestructura cloud puede reducir inversión inicial y facilitar la adaptación de recursos a la demanda.

### Cloud Provider

**Amazon Web Services (AWS)** es el proveedor de infraestructura utilizado en el Hito 3. Ofrece servicios de red (VPC), cómputo (EC2), almacenamiento (EBS) y gestión (IAM y Systems Manager).

### Cloud Broker

Un intermediario que puede facilitar la contratación o integración de servicios cloud. CloudMaint no ha utilizado un broker en el despliegue realizado.

### Cloud Auditor

Entidad o función responsable de evaluar de forma independiente aspectos de seguridad, cumplimiento y configuración de la infraestructura.

### Cloud Carrier

Proveedor responsable de la conectividad entre los usuarios y los servicios desplegados en la nube.

---

## 14. Tecnologías utilizadas

| Tecnología | Utilización |
|---|---|
| Java 21 | Lenguaje de los microservicios |
| Spring Boot, Spring Web y Spring Data JPA | APIs REST y persistencia |
| PostgreSQL | Bases de datos de activos e incidencias |
| Redis | Servicio auxiliar disponible para futuras optimizaciones |
| Maven | Construcción y pruebas |
| Docker | Contenerización |
| Docker Compose | Ejecución local y despliegue en EC2 |
| Nginx | Proxy inverso y servidor de la interfaz en AWS |
| Git y GitHub | Control de versiones y colaboración |
| GitHub Actions | Integración continua |
| GHCR | Registro de imágenes Docker |
| Terraform | Infraestructura como Código |
| HCP Terraform | Estado remoto y bloqueo del estado |
| AWS VPC, EC2 y EBS | Red, cómputo y almacenamiento |
| AWS IAM y Systems Manager | Permisos y acceso administrativo a EC2 |
| HTML, CSS y JavaScript | Interfaz web auxiliar |

Tecnologías como Kubernetes, Prometheus y Grafana quedan como posibles ampliaciones; no forman parte del despliegue implementado en el Hito 3.

---

## 15. Gestión del desarrollo

La rama principal es `main`. El desarrollo se organiza mediante ramas de funcionalidad, como `feature/terraform-iac`, y Pull Requests para integrar los cambios.

Se utilizan commits semánticos:

```text
feat: nueva funcionalidad
fix: corrección de errores
docs: documentación
refactor: refactorización
test: pruebas
```

Las historias de usuario se gestionan mediante GitHub Issues y siguen el formato:

```text
Como [rol],
quiero [acción],
para [beneficio].
```

Cada historia puede incorporar criterios de aceptación y tareas técnicas.

---

## 16. Estructura del repositorio

```text
CloudMaint/
├── asset-service/
│   ├── src/
│   ├── Dockerfile
│   └── pom.xml
├── incident-service/
│   ├── src/
│   │   └── main/resources/static/
│   ├── Dockerfile
│   └── pom.xml
├── infra/
│   └── terraform/
│       ├── main.tf
│       ├── providers.tf
│       ├── variables.tf
│       ├── outputs.tf
│       └── modules/
│           ├── network/
│           ├── compute/
│           └── storage/
├── deploy/
│   └── aws/
│       ├── nginx.conf
│       └── web/
├── docs/
│   └── hito3/
│       ├── README.md
│       └── capturas/
├── .github/
│   ├── workflows/ci.yml
│   ├── checkstyle.xml
│   ├── ISSUE_TEMPLATE/
│   └── PULL_REQUEST_TEMPLATE.md
├── .env.example
├── .gitignore
├── compose.yaml
├── compose.aws.yaml
└── README.md
```

Los archivos `.env`, `*.tfstate`, `*.tfvars` y los directorios locales `.terraform/` no deben incluirse en el repositorio. El archivo `.terraform.lock.hcl` sí debe mantenerse bajo control de versiones.

---

## 17. Hito 2 — Desarrollo, contenerización e integración continua

En el Hito 2 se completó:

- Contenerización multi-stage de los microservicios.
- Ejecución con usuarios no privilegiados.
- Entorno local reproducible mediante Docker Compose.
- Redes virtuales y volúmenes persistentes.
- Variables de entorno para la configuración.
- Pruebas automatizadas y análisis estático.
- Integración continua mediante GitHub Actions.
- Construcción y publicación de imágenes en GHCR.
- Lógica de incidencias, gravedad, prioridad y SLA.
- Interfaz web auxiliar para demostración.

---

## 18. Hito 3 — Infraestructura como Código en AWS

### Objetivo

Aprovisionar y comprobar una infraestructura reproducible mediante **Terraform**, desplegar CloudMaint sobre AWS y demostrar la detección y corrección de una desviación de configuración (*drift*).

### Infraestructura y organización

Se implementaron tres módulos Terraform:

- [`network`](infra/terraform/modules/network/): VPC, subredes pública y privada, Internet Gateway, tablas de rutas y Security Group.
- [`compute`](infra/terraform/modules/compute/): instancia EC2, perfil de instancia y rol IAM para Systems Manager.
- [`storage`](infra/terraform/modules/storage/): volumen EBS y asociación a EC2.

Configuración de laboratorio:

| Elemento | Configuración |
|---|---|
| Proveedor | AWS |
| Región | `eu-south-2` (Madrid) |
| VPC | `10.20.0.0/16` |
| Subred pública | `10.20.1.0/24` |
| Subred privada | `10.20.2.0/24` |
| Cómputo | EC2 `c7i-flex.large` |
| Disco del sistema | 20 GiB EBS gp3 cifrado |
| Disco de datos | 10 GiB EBS gp3 cifrado |
| Puerto de entrada | TCP `8082` limitado a una IP `/32` |
| Administración | AWS Systems Manager, sin SSH público |
| Estado remoto | HCP Terraform, workspace `cloudmaint-lab` |
| Modo de ejecución | Local |

La subred privada se definió como parte de la arquitectura de red, pero los contenedores se ejecutaron en una **única EC2 situada en la subred pública**. No se creó NAT Gateway ni base de datos gestionada.

### Aprovisionamiento

Las operaciones se realizaron con:

```bash
terraform init
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
```

El despliegue se realizó en dos etapas:

| Etapa | Recursos creados |
|---|---:|
| Red | 12 |
| Cómputo, almacenamiento e IAM | 6 |
| **Total** | **18** |

El estado de Terraform se almacenó de forma remota en **HCP Terraform**, evitando guardar archivos de estado local en Git.

### Despliegue de CloudMaint

La instancia ejecutó **seis contenedores** mediante [`compose.aws.yaml`](compose.aws.yaml):

- `asset-service` y `incident-service`, descargados de GHCR.
- `asset-db` e `incident-db`, basados en PostgreSQL.
- `redis`, como servicio auxiliar.
- `nginx`, como proxy inverso y servidor de la interfaz web.

La configuración de Nginx está disponible en [`deploy/aws/nginx.conf`](deploy/aws/nginx.conf). Los servicios internos no exponen puertos públicos; el acceso se concentra en `8082`.

El volumen EBS de datos se formateó con **XFS**, se montó en `/data/cloudmaint` y se configuró en `/etc/fstab` mediante UUID. Se utilizaron directorios separados para las dos bases de datos y Redis.

**La instalación de Docker Compose, el montaje del disco y el arranque de los contenedores se realizaron como pasos de configuración posteriores al aprovisionamiento**. No forman parte de una automatización completa en el `user_data` actual de Terraform.

### Verificación funcional y persistencia

Se comprobó que los seis contenedores estaban activos, las bases de datos y Redis respondían a sus comprobaciones de salud y ambas APIs devolvían respuestas HTTP `200 OK`.

Desde la interfaz se registraron activos e incidencias. Tras reiniciar los contenedores, los datos continuaron disponibles, verificando el uso del volumen EBS persistente.

### Experimento de Reconciler Pattern

Se modificó manualmente en AWS la descripción de la regla de entrada del Security Group correspondiente al puerto `8082`:

```text
Estado deseado: Acceso web autorizado a CloudMaint
Cambio manual:  DRIFT-MANUAL-HITO3
```

Terraform detectó la diferencia mediante `terraform plan`:

```text
Plan: 0 to add, 1 to change, 0 to destroy.
```

A continuación se ejecutó `terraform apply` y una nueva planificación confirmó la ausencia de diferencias. Se demostró así la reconciliación **explícita** entre el estado real y el deseado: Terraform no corrige los cambios automáticamente sin ejecutar la operación correspondiente.

### Destrucción controlada

Finalizadas las pruebas, se detuvieron los contenedores, se desmontó el volumen y se comprobó el plan de destrucción:

```text
Plan: 0 to add, 0 to change, 18 to destroy.
```

Se ejecutó `terraform destroy`, que finalizó con:

```text
Destroy complete! Resources: 18 destroyed.
```

El estado final quedó sin recursos gestionados. **La EC2, los volúmenes EBS y la VPC del laboratorio ya no están desplegados.** Se conserva el workspace de HCP Terraform y el código necesario para una futura reproducción, pero antes de volver a aprovisionar sería necesario disponer otra vez de los permisos IAM adecuados.

### Documentación y evidencias

Todos los detalles técnicos y las capturas del proceso están en:

- [Memoria del Hito 3](docs/hito3/README.md).
- [Evidencias gráficas](docs/hito3/capturas/).
- [Configuración Terraform](infra/terraform/).
- [Docker Compose para AWS](compose.aws.yaml).

---

## 19. Consideraciones de seguridad y reproducibilidad

El despliegue se realizó exclusivamente con fines académicos y de laboratorio.

- Se utilizó un usuario IAM diferente de la cuenta raíz de AWS.
- Se administró la instancia mediante AWS Systems Manager, sin abrir SSH al exterior.
- Se restringió el acceso al puerto `8082` a una dirección IP autorizada.
- PostgreSQL y Redis permanecieron accesibles únicamente desde las redes Docker correspondientes.
- Los volúmenes EBS se configuraron cifrados.
- Las contraseñas de las bases de datos se mantuvieron en `.env`, excluido del repositorio.
- El estado de Terraform se almacenó en HCP Terraform y no se versionó.
- Al finalizar, se destruyó la infraestructura y se retiraron los permisos de aprovisionamiento creados manualmente para las pruebas.

**Limitaciones del laboratorio:** el acceso web se realizó mediante HTTP sin TLS ni autenticación de usuarios finales; tampoco se incorporaron autoescalado, alta disponibilidad ni gestión automatizada de secretos. Son aspectos a resolver antes de un despliegue de producción.

Para reproducir el despliegue se necesitan una cuenta AWS con permisos apropiados, acceso al workspace remoto de HCP Terraform, configuración del perfil AWS, una IP autorizada en formato `/32` y la posterior preparación de Docker Compose y del volumen EBS. No se deben ejecutar `terraform apply` ni desplegar recursos sin revisar previamente sus costes y el plan generado.

---

## 20. Trabajo futuro

Entre las posibles ampliaciones del proyecto se encuentran:

- Automatizar por completo el despliegue de los contenedores tras aprovisionar EC2.
- Incorporar HTTPS, autenticación y gestión centralizada de secretos.
- Implantar observabilidad y métricas mediante Prometheus y Grafana.
- Evaluar escalado y orquestación mediante Kubernetes.
- Incorporar mecanismos efectivos de caché con Redis.
- Añadir pruebas de integración y despliegue continuo sobre un entorno cloud controlado.
