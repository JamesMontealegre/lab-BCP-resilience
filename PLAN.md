# Plan: Laboratorio de Pruebas de Resiliencia — PBOW-531

## Índice

1. [Visión general](#1-visión-general)
2. [Estructura del repositorio](#2-estructura-del-repositorio)
3. [Infraestructura Azure con Terraform](#3-infraestructura-azure-con-terraform)
4. [Microservicios ficticios](#4-microservicios-ficticios)
5. [Datos sintéticos SQL Server](#5-datos-sintéticos-sql-server)
6. [Inyección de fallos](#6-inyección-de-fallos)
7. [Automatización de escenarios de prueba](#7-automatización-de-escenarios-de-prueba)
8. [Métricas y criterios de éxito](#8-métricas-y-criterios-de-éxito)
9. [Integración con el ciclo de desarrollo](#9-integración-con-el-ciclo-de-desarrollo)
10. [Estimación de costos](#10-estimación-de-costos)
11. [Fases de implementación](#11-fases-de-implementación)

---

## 1. Visión general

### Objetivo

Crear un laboratorio autónomo que replique los **patrones de arquitectura** (no
la lógica de negocio) de los microservicios NTLC/MBOB para validar atributos de
calidad de resiliencia de forma automatizada, repetible e independiente del
ambiente DEV del banco.

### Qué NO es el laboratorio

- No es una réplica del core bancario ni de las reglas de negocio.
- No contiene datos reales ni sensibles.
- No depende de equipos externos del banco ni del mainframe CICS.
- No requiere acceso al DAAS ni al ambiente DEV de BCP.

### Qué SÍ es

- Una réplica fiel de la **topología de infraestructura**: AKS + Redis + SQL
  Server + Kafka (Event Hub) + Spring Boot.
- Microservicios ficticios que reproducen los **patrones de comunicación**:
  HTTP síncrono con caché Redis, consumidor Kafka con SQL Server, productor
  Kafka.
- Un banco de pruebas automatizado para validar las 4 capas de resiliencia
  definidas en PBOW-531.
- Infraestructura como código reproducible por cualquier miembro del Squad.

### Patrones que replica

| Patrón real                           | Réplica en laboratorio              |
|---------------------------------------|-------------------------------------|
| MS HTTP síncrono + Redis caché        | `lab-sync-service`                  |
| MS Kafka consumer + Redis + SQL       | `lab-async-consumer`                |
| MS Kafka producer                     | `lab-async-producer`                |
| Servicios externos (REST)             | `lab-stub-service` (respuestas controladas) |
| Health probes liveness/readiness      | Misma configuración actuator        |
| Socket keep-alive TCP                 | Misma configuración Lettuce         |
| Pool Lettuce calibrado                | Mismos parámetros por fórmula       |
| Pool Hikari calibrado                 | Mismos parámetros                   |

---

## 2. Estructura del repositorio

```
ntlc-resilience-lab/
├── terraform/                    # IaC — provisionar infra Azure
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── providers.tf
│   ├── modules/
│   │   ├── aks/                  # Cluster AKS
│   │   │   ├── main.tf
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   ├── redis/                # Azure Cache for Redis
│   │   │   ├── main.tf
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   ├── sql-server/           # Azure SQL Database
│   │   │   ├── main.tf
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   ├── event-hub/            # Azure Event Hub (Kafka)
│   │   │   ├── main.tf
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   └── monitoring/           # Log Analytics + Container Insights
│   │       ├── main.tf
│   │       ├── variables.tf
│   │       └── outputs.tf
│   ├── environments/
│   │   └── lab/
│   │       ├── terraform.tfvars  # Valores del laboratorio
│   │       └── backend.tf        # Estado remoto en Azure Storage
│   └── scripts/
│       ├── init-backend.sh       # Crear Storage Account para tfstate
│       └── destroy-all.sh        # Destruir todo (ahorro de créditos)
│
├── services/                     # Microservicios ficticios Spring Boot
│   ├── lab-sync-service/         # Patrón: HTTP síncrono + Redis
│   │   ├── pom.xml
│   │   ├── Dockerfile
│   │   └── src/
│   ├── lab-async-consumer/       # Patrón: Kafka consumer + Redis + SQL
│   │   ├── pom.xml
│   │   ├── Dockerfile
│   │   └── src/
│   ├── lab-async-producer/       # Patrón: Kafka producer (inyector)
│   │   ├── pom.xml
│   │   ├── Dockerfile
│   │   └── src/
│   └── lab-stub-service/         # Stubs de servicios externos
│       ├── pom.xml
│       ├── Dockerfile
│       └── src/
│
├── k8s/                          # Manifiestos Kubernetes
│   ├── base/                     # Kustomize base
│   │   ├── kustomization.yaml
│   │   ├── namespace.yaml
│   │   ├── lab-sync-service/
│   │   │   ├── deployment.yaml
│   │   │   ├── service.yaml
│   │   │   └── configmap.yaml
│   │   ├── lab-async-consumer/
│   │   │   ├── deployment.yaml
│   │   │   ├── service.yaml
│   │   │   └── configmap.yaml
│   │   ├── lab-async-producer/
│   │   │   ├── deployment.yaml
│   │   │   ├── service.yaml
│   │   │   └── configmap.yaml
│   │   ├── lab-stub-service/
│   │   │   ├── deployment.yaml
│   │   │   ├── service.yaml
│   │   │   └── configmap.yaml
│   │   └── lab-sql-runner/       # Pod utilitario para consultas SQL
│   │       ├── deployment.yaml
│   │       └── configmap.yaml    # Scripts SQL montados como volumen
│   └── overlays/
│       └── lab/
│           ├── kustomization.yaml
│           └── patches/          # Patches específicos del lab
│
├── chaos/                        # Escenarios de inyección de fallos
│   ├── network-policies/         # Calico NetworkPolicies (deny por puerto)
│   │   ├── block-redis.yaml
│   │   ├── block-sqlserver.yaml
│   │   └── block-kafka.yaml
│   ├── chaos-mesh/               # Experimentos Chaos Mesh (requerido para R-09)
│   │   ├── redis-partition.yaml      # Simula Live Migration (corta TCP establecido)
│   │   ├── redis-network-delay.yaml  # Latencia en Redis
│   │   ├── sql-network-partition.yaml
│   │   └── kafka-partition.yaml
│   └── scenarios/                # Scripts bash orquestadores
│       ├── common.sh             # Funciones: logging, wait, assert, sql_query
│       ├── dim1-health-probes.sh # Dimensión 1 completa
│       ├── dim1-scenario-keepalive.sh  # R-09: socket keep-alive (Chaos Mesh)
│       ├── dim2-async-processing.sh    # Dimensión 2 completa
│       └── run-all.sh            # Ejecutar toda la suite
│
├── sql/                          # Scripts SQL para datos sintéticos
│   ├── 01-schema.sql             # DDL: tablas que replican el patrón
│   ├── 02-seed-data.sql          # Datos sintéticos iniciales
│   └── 03-reset-data.sql         # Reset entre pruebas
│
├── monitoring/                   # Dashboards y alertas
│   ├── grafana/
│   │   ├── dashboards/
│   │   │   ├── resilience-overview.json
│   │   │   └── test-execution.json
│   │   └── datasources/
│   │       └── prometheus.yaml
│   ├── prometheus/
│   │   └── prometheus-values.yaml  # Helm values para kube-prometheus-stack
│   └── servicemonitor.yaml         # Scrape /actuator/prometheus de los MS
│
├── docs/                         # Documentación del laboratorio
│   ├── setup-guide.md            # Guía paso a paso
│   ├── architecture.md           # Diagrama de arquitectura
│   ├── scenarios.md              # Catálogo de escenarios
│   └── runbook.md                # Guía de ejecución de pruebas
│
├── scripts/                       # Scripts de setup y operaciones
│   ├── create-secrets.sh          # Crear K8s Secrets con credenciales
│   ├── init-sql.sh                # Ejecutar schema + seed en SQL Server
│   └── setup-chaos-mesh.sh        # Instalar Chaos Mesh con Helm
│
├── .github/
│   └── workflows/
│       └── lab-ci.yaml           # CI: build imágenes + lint Terraform
│
├── Makefile                      # Comandos abreviados para el Squad
└── README.md
```

---

## 3. Infraestructura Azure con Terraform

### 3.1 Recursos a provisionar

| Recurso                     | SKU / Tier                    | Justificación                                      |
|-----------------------------|-------------------------------|-----------------------------------------------------|
| Resource Group              | —                             | `rg-ntlc-resilience-lab`                            |
| AKS Cluster                 | Standard_B2s (1 node pool)    | Mínimo viable; B-series es burstable y económico    |
| Azure Cache for Redis       | Basic C0 (250 MB)             | Replica el patrón; no necesita HA para el lab       |
| Azure SQL Database          | Basic (5 DTU)                 | Suficiente para datos sintéticos de baja carga      |
| Azure Event Hub             | Standard (1 TU, 1 partition)  | Standard requerido para consumer groups custom      |
| Azure Container Registry    | Basic                         | Almacenar imágenes Docker de los MS ficticios       |
| Azure Storage Account       | Standard LRS                  | Backend para Terraform state                        |
| Log Analytics Workspace     | Free tier (500 MB/día)        | Container Insights para métricas del cluster        |

### 3.2 Configuración AKS

```hcl
# Parámetros clave del cluster
resource "azurerm_kubernetes_cluster" "lab" {
  name                = "aks-ntlc-resilience-lab"
  location            = var.location        # "eastus2" para consistencia con DEV
  resource_group_name = azurerm_resource_group.lab.name
  dns_prefix          = "ntlc-lab"
  kubernetes_version  = "1.29"              # Misma versión que aksveu2ntlcd02

  default_node_pool {
    name                = "default"
    node_count          = 2                  # Mínimo para simular redistribución
    vm_size             = "Standard_B2s"     # 2 vCPU, 4 GB RAM
    os_disk_size_gb     = 30
    temporary_name_for_rotation = "tmppool"
  }

  identity {
    type = "SystemAssigned"
  }

  oms_agent {
    log_analytics_workspace_id = azurerm_log_analytics_workspace.lab.id
  }

  network_profile {
    network_plugin = "azure"                # CNI para NetworkPolicy support
    network_policy = "calico"               # Requerido para inyección de fallos
  }
}
```

**Decisión clave — `network_policy = "calico"`**: Las NetworkPolicies de
Kubernetes son la herramienta principal de inyección de fallos del laboratorio
(igual que en las pruebas de DEV). Calico las soporta nativamente en AKS.

### 3.3 Redis con SSL

```hcl
resource "azurerm_redis_cache" "lab" {
  name                = "redis-ntlc-resilience-lab"
  location            = var.location
  resource_group_name = azurerm_resource_group.lab.name
  capacity            = 0                    # C0
  family              = "C"
  sku_name            = "Basic"
  minimum_tls_version = "1.2"
  enable_non_ssl_port = false                # Solo SSL (6380), igual que producción

  redis_configuration {
    maxmemory_policy = "allkeys-lru"
  }
}
```

### 3.4 SQL Server

```hcl
resource "azurerm_mssql_server" "lab" {
  name                         = "sql-ntlc-resilience-lab"
  resource_group_name          = azurerm_resource_group.lab.name
  location                     = var.location
  version                      = "12.0"
  administrator_login          = var.sql_admin_user
  administrator_login_password = var.sql_admin_password

  azuread_administrator {
    login_username = var.aad_admin_username
    object_id      = var.aad_admin_object_id
  }
}

resource "azurerm_mssql_database" "lab" {
  name         = "ntlc-resilience-lab-db"
  server_id    = azurerm_mssql_server.lab.id
  collation    = "SQL_Latin1_General_CP1_CI_AS"
  sku_name     = "Basic"                     # 5 DTU, 2 GB max
  max_size_gb  = 2
}
```

### 3.5 Event Hub con protocolo Kafka

```hcl
resource "azurerm_eventhub_namespace" "lab" {
  name                = "ehub-ntlc-resilience-lab"
  location            = var.location
  resource_group_name = azurerm_resource_group.lab.name
  sku                 = "Standard"
  capacity            = 1                    # 1 Throughput Unit

  kafka_enabled       = true                 # Protocolo Kafka sobre Event Hub
}

# Standard tier requerido porque:
# - Basic no soporta consumer groups custom (solo $Default)
# - El lab usa group-id: lab-account-order-group en application.yml
# - Standard permite hasta 20 consumer groups y 7 días de retención

resource "azurerm_eventhub" "account_order" {
  name                = "lab-account-order-approval"  # Réplica del topic real
  namespace_name      = azurerm_eventhub_namespace.lab.name
  resource_group_name = azurerm_resource_group.lab.name
  partition_count     = 1
  message_retention   = 1                    # 1 día (mínimo; Standard permite hasta 7)
}

resource "azurerm_eventhub_authorization_rule" "lab_send_listen" {
  name                = "lab-send-listen"
  namespace_name      = azurerm_eventhub_namespace.lab.name
  eventhub_name       = azurerm_eventhub.account_order.name
  resource_group_name = azurerm_resource_group.lab.name
  listen              = true
  send                = true
  manage              = false
}

resource "azurerm_eventhub_consumer_group" "lab_consumer" {
  name                = "lab-account-order-group"
  namespace_name      = azurerm_eventhub_namespace.lab.name
  eventhub_name       = azurerm_eventhub.account_order.name
  resource_group_name = azurerm_resource_group.lab.name
}
```

### 3.6 Azure Container Registry + AcrPull

```hcl
resource "azurerm_container_registry" "lab" {
  name                = "acrntlcresiliencelab"
  resource_group_name = azurerm_resource_group.lab.name
  location            = var.location
  sku                 = "Basic"
  admin_enabled       = false
}

# AKS necesita permiso para pull de imágenes desde el ACR
resource "azurerm_role_assignment" "aks_acr_pull" {
  principal_id                     = azurerm_kubernetes_cluster.lab.kubelet_identity[0].object_id
  role_definition_name             = "AcrPull"
  scope                            = azurerm_container_registry.lab.id
  skip_service_principal_aad_check = true
}
```

### 3.7 SQL Server firewall (acceso desde AKS)

```hcl
# Permitir que los pods de AKS accedan a SQL Server
# Opción 1: Allow Azure services (más simple, menos restrictivo)
resource "azurerm_mssql_firewall_rule" "allow_azure_services" {
  name             = "AllowAzureServices"
  server_id        = azurerm_mssql_server.lab.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}
```

> **Nota**: `0.0.0.0` → `0.0.0.0` es la convención de Azure para "permitir
> servicios de Azure". Para el lab es suficiente. En producción se usarían
> VNet service endpoints o Private Link.

### 3.8 Terraform state remoto

Script `terraform/scripts/init-backend.sh` para crear el Storage Account:

```bash
#!/usr/bin/env bash
set -euo pipefail

RESOURCE_GROUP="rg-ntlc-resilience-lab-tfstate"
STORAGE_ACCOUNT="stntlclabtfstate"
CONTAINER="tfstate"
LOCATION="eastus2"

az group create --name "$RESOURCE_GROUP" --location "$LOCATION"
az storage account create \
  --name "$STORAGE_ACCOUNT" \
  --resource-group "$RESOURCE_GROUP" \
  --location "$LOCATION" \
  --sku Standard_LRS \
  --encryption-services blob
az storage container create \
  --name "$CONTAINER" \
  --account-name "$STORAGE_ACCOUNT"
```

### 3.9 Script de destrucción total (ahorro de créditos)

```bash
#!/usr/bin/env bash
# terraform/scripts/destroy-all.sh
# Destruye TODA la infra del lab para no consumir créditos cuando no se use
set -euo pipefail

echo "⚠ Esto destruirá TODA la infraestructura del laboratorio."
read -p "¿Continuar? (yes/no): " confirm
[[ "$confirm" == "yes" ]] || exit 0

cd "$(dirname "$0")/../environments/lab"
terraform destroy -auto-approve
```

### 3.10 Gestión de secretos Kubernetes

Los pods necesitan credenciales para conectarse a Redis, SQL Server y Event Hub.
Para el laboratorio se usa la opción más simple: creación manual con un script.

**Script** (`scripts/create-secrets.sh`):

```bash
#!/usr/bin/env bash
# Crear secretos de Kubernetes para el laboratorio.
# Ejecutar una vez después de terraform apply y antes de deploy.
#
# Requiere: kubectl configurado con el cluster del lab,
#           outputs de Terraform o valores del portal.
set -euo pipefail

NAMESPACE="resilience-lab"

# Crear namespace si no existe
kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -

echo "Ingrese las credenciales (obtenidas de terraform output o Azure Portal):"
read -rp "Redis host (e.g., redis-ntlc-resilience-lab.redis.cache.windows.net): " REDIS_HOST
read -rsp "Redis password (primary key): " REDIS_PASSWORD; echo
read -rp "SQL Server host (e.g., sql-ntlc-resilience-lab.database.windows.net): " SQL_HOST
read -rp "SQL database name: " SQL_DB
read -rp "SQL admin user: " SQL_USER
read -rsp "SQL admin password: " SQL_PASSWORD; echo
read -rsp "Event Hub connection string: " KAFKA_CONNECTION_STRING; echo

# Redis
kubectl create secret generic redis-credentials \
    --namespace "$NAMESPACE" \
    --from-literal=host="$REDIS_HOST" \
    --from-literal=password="$REDIS_PASSWORD" \
    --dry-run=client -o yaml | kubectl apply -f -

# SQL Server
kubectl create secret generic sql-credentials \
    --namespace "$NAMESPACE" \
    --from-literal=host="$SQL_HOST" \
    --from-literal=database="$SQL_DB" \
    --from-literal=username="$SQL_USER" \
    --from-literal=password="$SQL_PASSWORD" \
    --dry-run=client -o yaml | kubectl apply -f -

# Kafka (Event Hub)
kubectl create secret generic kafka-credentials \
    --namespace "$NAMESPACE" \
    --from-literal=connection-string="$KAFKA_CONNECTION_STRING" \
    --dry-run=client -o yaml | kubectl apply -f -

echo "Secretos creados en namespace $NAMESPACE"
kubectl get secrets -n "$NAMESPACE"
```

> **Evolución futura**: Si el laboratorio se integra con un pipeline CI/CD
> más maduro, se puede migrar a Azure Key Vault + CSI Secrets Store Driver,
> que es el patrón usado en el ambiente DEV real del banco.

---

## 4. Microservicios ficticios

### 4.1 `lab-sync-service` — Patrón HTTP síncrono + Redis

**Replica**: `channel-ntlc-user-session-v1`, `business-transaction-user-v2`

**Comportamiento**:
- Expone endpoints REST simples (`/api/session`, `/api/transaction`)
- Cada endpoint lee/escribe en Redis (simulando caché de sesión/JWT)
- Configurable con las mismas propiedades de resiliencia de los MS reales

**Endpoints**:

| Método | Path                         | Comportamiento                           |
|--------|------------------------------|------------------------------------------|
| GET    | `/api/session/{id}`          | Lee clave de Redis; 404 si no existe     |
| POST   | `/api/session`               | Escribe clave en Redis con TTL           |
| DELETE | `/api/session/{id}`          | Elimina clave de Redis                   |
| GET    | `/api/health/liveness`       | Actuator liveness group                  |
| GET    | `/api/health/readiness`      | Actuator readiness group (incluye Redis) |

**application.yml** (configuración de resiliencia — mismos parámetros que MS1):

```yaml
spring:
  data:
    redis:
      host: ${REDIS_HOST}
      port: 6380
      ssl:
        enabled: true
      password: ${REDIS_PASSWORD}
      timeout: 1000ms
      lettuce:
        pool:
          max-active: 8
          max-idle: 4
          min-idle: 2
          max-wait: 173ms
        shutdown-timeout: 5000ms
        # Socket keep-alive TCP (capa 1 de resiliencia)
      client-type: lettuce

  # Health groups (capa 4 de resiliencia)
management:
  endpoint:
    health:
      group:
        liveness:
          include: livenessState
          show-details: always
        readiness:
          include: readinessState,redis
          show-details: always
      probes:
        enabled: true
  health:
    livenessstate:
      enabled: true
    readinessstate:
      enabled: true

server:
  port: 18080
```

**Configuración de socket keep-alive** (clase Java):

```java
@Configuration
public class RedisSocketConfig {

    @Bean
    public LettuceClientConfigurationBuilderCustomizer lettuceCustomizer() {
        return builder -> builder.clientOptions(
            ClientOptions.builder()
                .socketOptions(
                    SocketOptions.builder()
                        .keepAlive(SocketOptions.KeepAliveOptions.builder()
                            .enable()
                            .idle(Duration.ofSeconds(3))
                            .interval(Duration.ofSeconds(3))
                            .count(1)
                            .build())
                        .tcpUserTimeout(
                            SocketOptions.TcpUserTimeoutOptions.builder()
                                .enable()
                                .tcpUserTimeout(Duration.ofSeconds(10))
                                .build())
                        .build())
                .build());
    }
}
```

### 4.2 `lab-async-consumer` — Patrón Kafka consumer + Redis + SQL

**Replica**: `app-ntlc-account-order-v1`

**Comportamiento**:
- Consume mensajes del topic `lab-account-order-approval`
- Por cada mensaje:
  1. Lee un registro de SQL Server (simula `findUsersByIdSendTray`)
  2. Lee/valida token en Redis (simula caché JWT)
  3. Llama al `lab-stub-service` por HTTP (simula llamadas a otros MS)
  4. Actualiza el statusCode en SQL Server
- Implementa `doFinally` para garantizar actualización de estado

**Mensaje de entrada** (mismo patrón que `EventAccountOpeningMessage`):

```java
public record LabOrderMessage(
    String action,    // "SEND" | "CANCEL"
    Integer requestId // PK en SQL Server
) {}
```

**Flujo simplificado**:

```
Topic: lab-account-order-approval
    │
    ▼
KafkaListener.onMessage(LabOrderMessage)
    │
    ├── 1. orderRepository.findByRequestIdAndStatus(requestId, "EN_PROCESO")
    │      └── SQL Server: SELECT * FROM lab_order WHERE ...
    │
    ├── 2. redisTemplate.opsForValue().get("jwt:" + userId)
    │      └── Redis: GET jwt:{userId}
    │
    ├── 3. stubClient.validatePerson(personId)
    │      └── HTTP GET → lab-stub-service/api/person/{id}
    │
    ├── 4. stubClient.createAccount(request)
    │      └── HTTP POST → lab-stub-service/api/account
    │
    └── doFinally:
        └── orderRepository.updateStatus(requestId, "PROCESADO")
            └── SQL Server: UPDATE lab_order SET status = ...
```

**application.yml** (configuración de resiliencia — mismos parámetros que
MS_async):

```yaml
spring:
  data:
    redis:
      host: ${REDIS_HOST}
      port: 6380
      ssl:
        enabled: true
      password: ${REDIS_PASSWORD}
      timeout: 1000ms
      lettuce:
        pool:
          max-active: 4
          max-idle: 2
          min-idle: 1
          max-wait: 100ms
        shutdown-timeout: 5000ms

  datasource:
    url: jdbc:sqlserver://${SQL_HOST}:1433;databaseName=${SQL_DB};encrypt=true;trustServerCertificate=true
    username: ${SQL_USER}
    password: ${SQL_PASSWORD}
    hikari:
      connection-timeout: 5000
      keepalive-time: 30000
      connection-test-query: SELECT 1
      maximum-pool-size: 5
      minimum-idle: 2

  kafka:
    bootstrap-servers: ${KAFKA_BOOTSTRAP_SERVERS}
    consumer:
      group-id: lab-account-order-group
      auto-offset-reset: earliest
      key-deserializer: org.apache.kafka.common.serialization.StringDeserializer
      value-deserializer: org.springframework.kafka.support.serializer.JsonDeserializer
    properties:
      security.protocol: SASL_SSL
      sasl.mechanism: PLAIN
      sasl.jaas.config: >
        org.apache.kafka.common.security.plain.PlainLoginModule required
        username="$ConnectionString"
        password="${KAFKA_CONNECTION_STRING}";

management:
  endpoint:
    health:
      group:
        liveness:
          include: livenessState
          show-details: always
        readiness:
          include: readinessState,redis,db
          show-details: always
      probes:
        enabled: true
```

### 4.3 `lab-async-producer` — Inyector de mensajes Kafka

**Propósito**: Enviar mensajes controlados al topic para disparar el flujo del
consumer. Usado en las pruebas de Dimensión 2.

**Endpoints**:

| Método | Path                  | Comportamiento                              |
|--------|-----------------------|---------------------------------------------|
| POST   | `/api/produce`        | Envía un `LabOrderMessage` al topic         |
| POST   | `/api/produce/batch`  | Envía N mensajes (para pruebas de carga)    |
| GET    | `/api/produce/status` | Estado del producer (conectado al broker)    |

### 4.4 `lab-stub-service` — Stubs de servicios externos

**Propósito**: Reemplaza los servicios externos reales (business-person-command,
business-card, business-saving-account, etc.) con respuestas controladas.

**Endpoints stub**:

| Método | Path                    | Respuesta                                  |
|--------|-------------------------|---------------------------------------------|
| GET    | `/api/person/{id}`      | JSON fijo con datos ficticios de persona    |
| POST   | `/api/account`          | JSON fijo simulando creación de cuenta      |
| GET    | `/api/card/{id}`        | JSON fijo con datos ficticios de tarjeta    |
| POST   | `/api/evaluation`       | JSON fijo simulando resultado de evaluación |

**Configurabilidad** — cada endpoint acepta query params para simular fallos:

```
GET /api/person/123?delay=5000     → responde después de 5 segundos
GET /api/person/123?status=500     → responde con HTTP 500
GET /api/person/123?timeout=true   → nunca responde (connection timeout)
```

Esto permite probar el comportamiento del `lab-async-consumer` cuando sus
dependencias HTTP fallan.

### 4.5 `lab-sql-runner` — Pod utilitario para consultas SQL

**Propósito**: Ejecutar consultas SQL Server desde los scripts de prueba sin
depender de que los MS ficticios tengan `mssql-tools` instalado (la imagen
`eclipse-temurin:17-jre-alpine` no los incluye).

**Deployment** (`k8s/base/lab-sql-runner/deployment.yaml`):

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: lab-sql-runner
  namespace: resilience-lab
spec:
  replicas: 1
  selector:
    matchLabels:
      app: lab-sql-runner
  template:
    metadata:
      labels:
        app: lab-sql-runner
    spec:
      containers:
        - name: sql-runner
          image: mcr.microsoft.com/mssql-tools18:latest
          # Mantener el pod corriendo (no tiene servicio propio)
          command: ["sleep", "infinity"]
          env:
            - name: SQL_HOST
              valueFrom:
                secretKeyRef:
                  name: sql-credentials
                  key: host
            - name: SQL_USER
              valueFrom:
                secretKeyRef:
                  name: sql-credentials
                  key: username
            - name: SQL_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: sql-credentials
                  key: password
            - name: SQL_DB
              valueFrom:
                secretKeyRef:
                  name: sql-credentials
                  key: database
          # Montar scripts SQL para reset entre pruebas
          volumeMounts:
            - name: sql-scripts
              mountPath: /scripts
      volumes:
        - name: sql-scripts
          configMap:
            name: sql-scripts
          resources:
            requests:
              memory: "64Mi"
              cpu: "50m"
            limits:
              memory: "128Mi"
              cpu: "100m"
```

**ConfigMap con scripts SQL** (`k8s/base/lab-sql-runner/configmap.yaml`):

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: sql-scripts
  namespace: resilience-lab
data:
  01-schema.sql: |
    # Contenido de sql/01-schema.sql (se copia al ConfigMap)
  02-seed-data.sql: |
    # Contenido de sql/02-seed-data.sql
  03-reset-data.sql: |
    # Contenido de sql/03-reset-data.sql
```

Los scripts de prueba usan las funciones `sql_query` y `sql_file` de `common.sh`
que delegan al pod `lab-sql-runner` (ver sección 7.1).

### 4.6 Dockerfile común

Todos los servicios usan el mismo patrón de Dockerfile multi-stage:

```dockerfile
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /app
COPY pom.xml .
RUN mvn dependency:go-offline -B
COPY src ./src
RUN mvn package -DskipTests -B

FROM eclipse-temurin:17-jre-alpine
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
EXPOSE 18080

# JVM flags para contenedores
ENV JAVA_OPTS="-XX:MaxRAMPercentage=75.0 -XX:+UseG1GC"
ENTRYPOINT ["sh", "-c", "java $JAVA_OPTS -jar app.jar"]
```

### 4.6 Deployment Kubernetes (ejemplo lab-sync-service)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: lab-sync-service
  namespace: resilience-lab
spec:
  replicas: 1
  selector:
    matchLabels:
      app: lab-sync-service
  template:
    metadata:
      labels:
        app: lab-sync-service
    spec:
      containers:
        - name: lab-sync-service
          image: ${ACR_LOGIN_SERVER}/lab-sync-service:latest
          ports:
            - containerPort: 18080
          env:
            - name: REDIS_HOST
              valueFrom:
                secretKeyRef:
                  name: redis-credentials
                  key: host
            - name: REDIS_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: redis-credentials
                  key: password
          # Health probes — configuración idéntica a producción
          livenessProbe:
            httpGet:
              path: /api/health/liveness
              port: 18080
            initialDelaySeconds: 30
            periodSeconds: 10
            failureThreshold: 3
          readinessProbe:
            httpGet:
              path: /api/health/readiness
              port: 18080
            initialDelaySeconds: 15
            periodSeconds: 5
            failureThreshold: 3
          resources:
            requests:
              memory: "256Mi"
              cpu: "250m"
            limits:
              memory: "512Mi"
              cpu: "500m"
```

---

## 5. Datos sintéticos SQL Server

### 5.1 Schema (replica el patrón, no las tablas reales)

```sql
-- 01-schema.sql
-- Replica la estructura funcional de ntlc_organization_account_order.detail_template

CREATE TABLE lab_order (
    id            INT IDENTITY(1,1) PRIMARY KEY,
    request_id    INT NOT NULL,
    person_id     VARCHAR(20) NOT NULL,       -- Identificador ficticio
    person_type   VARCHAR(10) NOT NULL,        -- 'CLIENTE' | 'NO_CLIENTE'
    status_code   VARCHAR(20) NOT NULL,        -- 'EN_PROCESO' | 'PROCESADO' | 'ERROR'
    created_at    DATETIME2 DEFAULT GETDATE(),
    updated_at    DATETIME2 DEFAULT GETDATE(),
    INDEX idx_request_status (request_id, status_code)
);

-- Tabla para tracking de ejecuciones de prueba
CREATE TABLE lab_test_execution (
    id             INT IDENTITY(1,1) PRIMARY KEY,
    test_name      VARCHAR(100) NOT NULL,
    scenario       VARCHAR(50) NOT NULL,
    started_at     DATETIME2 DEFAULT GETDATE(),
    completed_at   DATETIME2 NULL,
    result         VARCHAR(20) NULL,          -- 'PASS' | 'FAIL' | 'TIMEOUT'
    details        NVARCHAR(MAX) NULL
);
```

### 5.2 Datos semilla

```sql
-- 02-seed-data.sql
-- Datos suficientes para ejecutar las pruebas de Dimensión 2

INSERT INTO lab_order (request_id, person_id, person_type, status_code) VALUES
(1001, 'P-FICTICIO-001', 'CLIENTE',    'EN_PROCESO'),
(1002, 'P-FICTICIO-002', 'CLIENTE',    'EN_PROCESO'),
(1003, 'P-FICTICIO-003', 'NO_CLIENTE', 'EN_PROCESO'),
(1004, 'P-FICTICIO-004', 'CLIENTE',    'EN_PROCESO'),
(1005, 'P-FICTICIO-005', 'NO_CLIENTE', 'EN_PROCESO'),
-- Registros ya procesados (para validar que no se reprocesan)
(2001, 'P-FICTICIO-010', 'CLIENTE',    'PROCESADO'),
(2002, 'P-FICTICIO-011', 'CLIENTE',    'PROCESADO');
```

### 5.3 Script de reset

```sql
-- 03-reset-data.sql
-- Resetea datos a estado inicial entre pruebas

UPDATE lab_order SET status_code = 'EN_PROCESO', updated_at = GETDATE()
WHERE request_id BETWEEN 1001 AND 1005;

DELETE FROM lab_test_execution;
```

---

## 6. Inyección de fallos

### 6.1 Estrategia de dos niveles

**Nivel 1 — Calico NetworkPolicies** (principal, para bloquear nuevas conexiones):
- Mismo mecanismo usado en las pruebas reales de DEV
- Control granular por puerto y servicio destino
- Cleanup automático con `trap ... EXIT`
- Usa Calico CRD (`crd.projectcalico.org/v1`) en lugar de las NetworkPolicies
  vanilla de Kubernetes, para soportar reglas explícitas de `Deny` por puerto
  sin afectar tráfico interno del cluster (kubelet, kube-dns, Azure IMDS)

**Nivel 2 — Chaos Mesh** (requerido para validar socket keep-alive):
- **Network partition**: Corta conexiones TCP **ya establecidas** (simula Live
  Migration de Azure). Imprescindible para validar R-09 (keep-alive ≤ 6s)
- Network delay, packet loss
- Pod kill, stress de CPU/memoria
- Se instala con Helm en el cluster

> **Decisión clave**: Las NetworkPolicies de Kubernetes (incluso con Calico)
> operan a nivel de *establecimiento de conexión*. No cortan conexiones TCP ya
> establecidas. El incidente original de Live Migration cortó conexiones
> **existentes** silenciosamente. Por eso Chaos Mesh con `action: partition` es
> **imprescindible** para validar que el socket keep-alive detecta la ruptura,
> y no es una herramienta opcional para "escenarios futuros".

### 6.2 Calico NetworkPolicies para inyección de fallos

> **Nota sobre el enfoque**: Se usa Calico `NetworkPolicy` CRD con reglas
> explícitas de `Deny` por puerto destino, en lugar del enfoque de whitelist
> (listar solo los puertos permitidos). El enfoque de whitelist bloquearía
> también el tráfico interno del cluster — kubelet health checks (10250),
> Azure IMDS (169.254.169.254:80), métricas de node-exporter, etc. — causando
> falsos positivos en las pruebas.

**Bloqueo Redis** (`chaos/network-policies/block-redis.yaml`):

```yaml
# Calico NetworkPolicy CRD — bloquea SOLO el puerto 6380 (Redis SSL)
# sin afectar tráfico interno del cluster ni otros servicios
apiVersion: crd.projectcalico.org/v1
kind: NetworkPolicy
metadata:
  name: block-redis
  namespace: resilience-lab
spec:
  selector: app == 'lab-sync-service' || app == 'lab-async-consumer'
  types:
    - Egress
  egress:
    # Regla 1: Denegar explícitamente el tráfico a Redis (puerto 6380)
    - action: Deny
      protocol: TCP
      destination:
        ports:
          - 6380
    # Regla 2: Permitir todo lo demás (implícito en Calico si no hay
    # otra política, pero lo hacemos explícito para claridad)
    - action: Allow
```

**Bloqueo SQL Server** (`chaos/network-policies/block-sqlserver.yaml`):

```yaml
apiVersion: crd.projectcalico.org/v1
kind: NetworkPolicy
metadata:
  name: block-sqlserver
  namespace: resilience-lab
spec:
  selector: app == 'lab-async-consumer'
  types:
    - Egress
  egress:
    - action: Deny
      protocol: TCP
      destination:
        ports:
          - 1433
    - action: Allow
```

**Bloqueo Kafka** (`chaos/network-policies/block-kafka.yaml`):

```yaml
apiVersion: crd.projectcalico.org/v1
kind: NetworkPolicy
metadata:
  name: block-kafka
  namespace: resilience-lab
spec:
  selector: app == 'lab-async-consumer'
  types:
    - Egress
  egress:
    - action: Deny
      protocol: TCP
      destination:
        ports:
          - 9093
    - action: Allow
```

> **Nota de compatibilidad**: Los scripts de cleanup deben usar
> `kubectl delete networkpolicy.crd.projectcalico.org` en lugar de
> `kubectl delete networkpolicy` (vanilla). Ver sección 7.1 para las
> funciones actualizadas de `common.sh`.

### 6.3 Chaos Mesh — Nivel 2 (requerido para R-09)

Instalación con Helm:

```bash
helm repo add chaos-mesh https://charts.chaos-mesh.org
helm install chaos-mesh chaos-mesh/chaos-mesh \
  --namespace chaos-testing \
  --create-namespace \
  --set chaosDaemon.runtime=containerd \
  --set chaosDaemon.socketPath=/run/containerd/containerd.sock
```

**Experimento principal — Network partition en Redis** (simula Live Migration):

Este es el experimento que replica el incidente original. Corta las conexiones
TCP **ya establecidas** entre el pod y Redis, forzando al socket keep-alive a
detectar la ruptura.

```yaml
# chaos/chaos-mesh/redis-partition.yaml
apiVersion: chaos-mesh.org/v1alpha1
kind: NetworkChaos
metadata:
  name: redis-partition
  namespace: resilience-lab
spec:
  action: partition
  mode: all
  selector:
    namespaces:
      - resilience-lab
    labelSelectors:
      app: lab-sync-service
  direction: to
  externalTargets:
    - "${REDIS_HOST}"
  duration: "120s"
```

**Experimento — Network delay en Redis** (para pruebas de latencia futuras):

```yaml
# chaos/chaos-mesh/redis-network-delay.yaml
apiVersion: chaos-mesh.org/v1alpha1
kind: NetworkChaos
metadata:
  name: redis-network-delay
  namespace: resilience-lab
spec:
  action: delay
  mode: all
  selector:
    namespaces:
      - resilience-lab
    labelSelectors:
      app: lab-sync-service
  delay:
    latency: "500ms"
    correlation: "100"
    jitter: "0ms"
  direction: to
  externalTargets:
    - "${REDIS_HOST}"
  duration: "120s"
```

### 6.4 Escenario de validación de socket keep-alive (R-09)

Este escenario no se puede cubrir con NetworkPolicies. Requiere Chaos Mesh.

**Script** (`chaos/scenarios/dim1-scenario-keepalive.sh`):

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/common.sh"

APP="lab-sync-service"

cleanup() {
    log_info "Cleanup: removing Chaos Mesh experiments"
    kubectl delete networkchaos redis-partition -n resilience-lab --ignore-not-found
}
trap cleanup EXIT

log_test "R-09: Socket keep-alive detecta conexión rota ≤ 6 segundos"

# 1. Calentar la conexión: hacer varios requests para que Lettuce establezca
#    conexiones persistentes al pool
POD=$(kubectl get pods -n "$NAMESPACE" -l "app=${APP}" \
    -o jsonpath='{.items[0].metadata.name}')

for i in $(seq 1 5); do
    kubectl exec -n "$NAMESPACE" "$POD" -- \
        curl -s "http://localhost:18080/api/session/warmup-${i}" > /dev/null 2>&1 || true
done
log_info "Pool calentado con 5 requests"

# 2. Aplicar partition (corta conexiones establecidas)
log_info "Aplicando Chaos Mesh partition hacia Redis..."
kubectl apply -f "$SCRIPT_DIR/../chaos-mesh/redis-partition.yaml"

# 3. Medir cuánto tarda el siguiente request en fallar
#    Con keep-alive idle=3s, interval=3s, count=1 → detección en ≤ 6s
#    Con tcp-user-timeout=10s → timeout absoluto de 10s
START=$(date +%s%N)
kubectl exec -n "$NAMESPACE" "$POD" -- \
    curl -s -o /dev/null -w "%{http_code}" --max-time 15 \
    "http://localhost:18080/api/session/test-keepalive" 2>/dev/null || true
END=$(date +%s%N)

ELAPSED_MS=$(( (END - START) / 1000000 ))
log_info "Tiempo hasta detección de fallo: ${ELAPSED_MS}ms"

if [[ $ELAPSED_MS -le 10000 ]]; then
    record_result "dim1" "R09-keepalive-detection" "PASS" "detection_ms=$ELAPSED_MS"
    log_test "PASS: Conexión rota detectada en ${ELAPSED_MS}ms (≤ 10s)"
else
    record_result "dim1" "R09-keepalive-detection" "FAIL" "detection_ms=$ELAPSED_MS"
    log_error "FAIL: Detección tardó ${ELAPSED_MS}ms (> 10s)"
fi
```

---

## 7. Automatización de escenarios de prueba

### 7.1 Funciones comunes (`chaos/scenarios/common.sh`)

```bash
#!/usr/bin/env bash
# Funciones compartidas por todos los scripts de prueba
set -euo pipefail

NAMESPACE="resilience-lab"
RESULTS_DIR="$(dirname "$0")/../../test-results/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RESULTS_DIR"

# Colores para output
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

log_info()  { echo -e "${GREEN}[INFO]${NC}  $(date +%H:%M:%S) $*"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC}  $(date +%H:%M:%S) $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $(date +%H:%M:%S) $*"; }
log_test()  { echo -e "${GREEN}[TEST]${NC}  $(date +%H:%M:%S) $*"; }

# Espera a que un pod alcance un estado de health probe específico
wait_for_health() {
    local app_label="$1"   # e.g. "lab-sync-service"
    local probe="$2"       # "liveness" | "readiness"
    local expected="$3"    # "UP" | "DOWN"
    local timeout="$4"     # segundos
    local endpoint

    if [[ "$probe" == "liveness" ]]; then
        endpoint="/api/health/liveness"
    else
        endpoint="/api/health/readiness"
    fi

    local pod_name
    pod_name=$(kubectl get pods -n "$NAMESPACE" -l "app=${app_label}" \
        -o jsonpath='{.items[0].metadata.name}')

    local elapsed=0
    while [[ $elapsed -lt $timeout ]]; do
        local status
        status=$(kubectl exec -n "$NAMESPACE" "$pod_name" -- \
            curl -s -o /dev/null -w "%{http_code}" \
            "http://localhost:18080${endpoint}" 2>/dev/null || echo "000")

        if [[ "$expected" == "UP" && "$status" == "200" ]]; then
            log_info "$app_label $probe is UP (HTTP $status)"
            return 0
        elif [[ "$expected" == "DOWN" && "$status" != "200" ]]; then
            log_info "$app_label $probe is DOWN (HTTP $status)"
            return 0
        fi

        sleep 5
        elapsed=$((elapsed + 5))
    done

    log_error "Timeout: $app_label $probe did not reach $expected in ${timeout}s"
    return 1
}

# Verifica que un pod NO se reinicia durante una ventana de tiempo
assert_no_restart() {
    local app_label="$1"
    local window="$2"  # segundos

    local restarts_before
    restarts_before=$(kubectl get pods -n "$NAMESPACE" -l "app=${app_label}" \
        -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}')

    sleep "$window"

    local restarts_after
    restarts_after=$(kubectl get pods -n "$NAMESPACE" -l "app=${app_label}" \
        -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}')

    if [[ "$restarts_before" == "$restarts_after" ]]; then
        log_test "PASS: $app_label no restarts during ${window}s window"
        return 0
    else
        log_error "FAIL: $app_label restarted ($restarts_before → $restarts_after)"
        return 1
    fi
}

# Aplica una Calico NetworkPolicy y registra cleanup automático
apply_network_policy() {
    local policy_file="$1"
    log_info "Applying Calico NetworkPolicy: $policy_file"
    kubectl apply -f "$policy_file"
}

remove_network_policy() {
    local policy_name="$1"
    log_info "Removing Calico NetworkPolicy: $policy_name"
    kubectl delete networkpolicy.crd.projectcalico.org "$policy_name" \
        -n "$NAMESPACE" --ignore-not-found
}

# Ejecuta una consulta SQL usando el pod utilitario lab-sql-runner
# Uso: sql_query "SELECT status_code FROM lab_order WHERE request_id=1001"
sql_query() {
    local query="$1"
    kubectl exec -n "$NAMESPACE" deploy/lab-sql-runner -- \
        /opt/mssql-tools18/bin/sqlcmd \
        -S "$SQL_HOST" -U "$SQL_USER" -P "$SQL_PASSWORD" \
        -d "$SQL_DB" -C -Q "$query" -h -1 -W 2>/dev/null | tr -d '[:space:]'
}

# Ejecuta un script SQL desde un archivo
# Uso: sql_file "/scripts/03-reset-data.sql"
sql_file() {
    local file="$1"
    kubectl exec -n "$NAMESPACE" deploy/lab-sql-runner -- \
        /opt/mssql-tools18/bin/sqlcmd \
        -S "$SQL_HOST" -U "$SQL_USER" -P "$SQL_PASSWORD" \
        -d "$SQL_DB" -C -i "$file" 2>/dev/null
}

# Registrar resultado de test
record_result() {
    local test_name="$1"
    local scenario="$2"
    local result="$3"  # PASS | FAIL
    local details="${4:-}"

    echo "${test_name},${scenario},${result},$(date -Iseconds),${details}" \
        >> "$RESULTS_DIR/results.csv"
}
```

### 7.2 Dimensión 1 — Health probes (`chaos/scenarios/dim1-health-probes.sh`)

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/common.sh"

APP_SYNC="lab-sync-service"
APP_ASYNC="lab-async-consumer"
NP_DIR="$SCRIPT_DIR/../network-policies"

# Cleanup automático al salir
cleanup() {
    log_info "Cleanup: removing all test NetworkPolicies"
    remove_network_policy "block-redis"
    remove_network_policy "block-sqlserver"
    remove_network_policy "block-kafka"
}
trap cleanup EXIT

echo "============================================"
echo " DIMENSIÓN 1 — HEALTH PROBES"
echo " Fecha: $(date -Iseconds)"
echo "============================================"

# ─── Escenario A: Estado base ───
log_test "Escenario A: Estado base — todos los probes UP"

wait_for_health "$APP_SYNC"  "liveness"  "UP" 30
wait_for_health "$APP_SYNC"  "readiness" "UP" 30
wait_for_health "$APP_ASYNC" "liveness"  "UP" 30
wait_for_health "$APP_ASYNC" "readiness" "UP" 30

record_result "dim1" "A-sync-liveness"  "PASS"
record_result "dim1" "A-sync-readiness" "PASS"
record_result "dim1" "A-async-liveness"  "PASS"
record_result "dim1" "A-async-readiness" "PASS"
log_test "Escenario A: COMPLETADO"

# ─── Escenario B: Bloqueo Redis ───
log_test "Escenario B: Bloqueo Redis — readiness DOWN, liveness UP, sin restart"

apply_network_policy "$NP_DIR/block-redis.yaml"

# lab-sync-service
log_info "Esperando 50s para que readiness detecte fallo Redis..."
sleep 50

wait_for_health "$APP_SYNC" "readiness" "DOWN" 30 && \
    record_result "dim1" "B-sync-readiness-down" "PASS" || \
    record_result "dim1" "B-sync-readiness-down" "FAIL"

wait_for_health "$APP_SYNC" "liveness" "UP" 10 && \
    record_result "dim1" "B-sync-liveness-up" "PASS" || \
    record_result "dim1" "B-sync-liveness-up" "FAIL"

assert_no_restart "$APP_SYNC" 30 && \
    record_result "dim1" "B-sync-no-restart" "PASS" || \
    record_result "dim1" "B-sync-no-restart" "FAIL"

# lab-async-consumer (también tiene Redis en readiness)
wait_for_health "$APP_ASYNC" "readiness" "DOWN" 30 && \
    record_result "dim1" "B-async-readiness-down" "PASS" || \
    record_result "dim1" "B-async-readiness-down" "FAIL"

wait_for_health "$APP_ASYNC" "liveness" "UP" 10 && \
    record_result "dim1" "B-async-liveness-up" "PASS" || \
    record_result "dim1" "B-async-liveness-up" "FAIL"

# Recuperación: remover NetworkPolicy → readiness debe volver a UP
remove_network_policy "block-redis"
log_info "NetworkPolicy removida. Esperando recuperación automática..."

wait_for_health "$APP_SYNC"  "readiness" "UP" 60 && \
    record_result "dim1" "B-sync-recovery" "PASS" || \
    record_result "dim1" "B-sync-recovery" "FAIL"

wait_for_health "$APP_ASYNC" "readiness" "UP" 60 && \
    record_result "dim1" "B-async-recovery" "PASS" || \
    record_result "dim1" "B-async-recovery" "FAIL"

log_test "Escenario B: COMPLETADO"

# ─── Escenario C: Bloqueo SQL Server (solo async-consumer) ───
log_test "Escenario C: Bloqueo SQL Server — readiness DOWN, liveness UP"

apply_network_policy "$NP_DIR/block-sqlserver.yaml"

log_info "Esperando 80s para que readiness detecte fallo SQL Server..."
sleep 80

wait_for_health "$APP_ASYNC" "readiness" "DOWN" 30 && \
    record_result "dim1" "C-async-readiness-down" "PASS" || \
    record_result "dim1" "C-async-readiness-down" "FAIL"

wait_for_health "$APP_ASYNC" "liveness" "UP" 10 && \
    record_result "dim1" "C-async-liveness-up" "PASS" || \
    record_result "dim1" "C-async-liveness-up" "FAIL"

assert_no_restart "$APP_ASYNC" 30 && \
    record_result "dim1" "C-async-no-restart" "PASS" || \
    record_result "dim1" "C-async-no-restart" "FAIL"

# Recuperación
remove_network_policy "block-sqlserver"
log_info "NetworkPolicy removida. Esperando recuperación automática..."

wait_for_health "$APP_ASYNC" "readiness" "UP" 90 && \
    record_result "dim1" "C-async-recovery" "PASS" || \
    record_result "dim1" "C-async-recovery" "FAIL"

log_test "Escenario C: COMPLETADO"

# ─── Resumen ───
echo ""
echo "============================================"
echo " RESULTADOS DIMENSIÓN 1"
echo "============================================"
column -t -s',' "$RESULTS_DIR/results.csv"
echo ""
echo "Resultados guardados en: $RESULTS_DIR/results.csv"
```

### 7.3 Dimensión 2 — Procesamiento asíncrono (`chaos/scenarios/dim2-async-processing.sh`)

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/common.sh"

APP_ASYNC="lab-async-consumer"
APP_PRODUCER="lab-async-producer"
NP_DIR="$SCRIPT_DIR/../network-policies"
SQL_DIR="$SCRIPT_DIR/../../sql"

cleanup() {
    log_info "Cleanup: removing NetworkPolicies and resetting data"
    remove_network_policy "block-redis"
    remove_network_policy "block-sqlserver"
    # Reset SQL data al estado inicial via pod utilitario
    sql_file "/scripts/03-reset-data.sql" || true
}
trap cleanup EXIT

PRODUCER_URL="http://lab-async-producer.${NAMESPACE}.svc.cluster.local:18080"

echo "============================================"
echo " DIMENSIÓN 2 — PROCESAMIENTO ASÍNCRONO"
echo " Fecha: $(date -Iseconds)"
echo "============================================"

# ─── Escenario D: Procesamiento normal (baseline) ───
log_test "Escenario D: Procesamiento normal sin fallos"

# Enviar mensaje con requestId=1001 (status EN_PROCESO en SQL)
kubectl exec -n "$NAMESPACE" deploy/"$APP_PRODUCER" -- \
    curl -s -X POST "$PRODUCER_URL/api/produce" \
    -H "Content-Type: application/json" \
    -d '{"action":"SEND","requestId":1001}'

log_info "Mensaje enviado. Esperando procesamiento..."
sleep 30

# Verificar que el statusCode cambió a PROCESADO
STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1001")

if [[ "$STATUS" == "PROCESADO" ]]; then
    record_result "dim2" "D-normal-processing" "PASS" "status=$STATUS"
    log_test "PASS: requestId=1001 procesado correctamente"
else
    record_result "dim2" "D-normal-processing" "FAIL" "status=$STATUS"
    log_error "FAIL: requestId=1001 status=$STATUS (esperado: PROCESADO)"
fi

# ─── Escenario E: Mensaje durante bloqueo Redis ───
log_test "Escenario E: Mensaje durante bloqueo Redis"

apply_network_policy "$NP_DIR/block-redis.yaml"
sleep 50  # Esperar a que readiness detecte el fallo

# Enviar mensaje con requestId=1002
kubectl exec -n "$NAMESPACE" deploy/"$APP_PRODUCER" -- \
    curl -s -X POST "$PRODUCER_URL/api/produce" \
    -H "Content-Type: application/json" \
    -d '{"action":"SEND","requestId":1002}'

log_info "Mensaje enviado durante bloqueo Redis. Esperando 30s..."
sleep 30

# Verificar que el statusCode NO cambió (el mensaje queda pendiente o en error)
STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1002")

log_info "Status durante fallo: $STATUS"
record_result "dim2" "E-redis-block-status" "INFO" "status_during_fault=$STATUS"

# Restaurar Redis
remove_network_policy "block-redis"
log_info "Redis restaurado. Esperando recuperación y procesamiento..."
sleep 60

# Verificar consistencia final
STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1002")

if [[ "$STATUS" == "PROCESADO" || "$STATUS" == "ERROR" ]]; then
    record_result "dim2" "E-redis-recovery-consistent" "PASS" "final_status=$STATUS"
    log_test "PASS: Estado final consistente ($STATUS)"
else
    record_result "dim2" "E-redis-recovery-consistent" "FAIL" "final_status=$STATUS"
    log_error "FAIL: Estado inconsistente ($STATUS)"
fi

# ─── Escenario F: Mensaje durante bloqueo SQL Server ───
log_test "Escenario F: Mensaje durante bloqueo SQL Server"

# Comportamiento esperado del Escenario F:
#
# Cuando SQL Server está bloqueado, el consumer NO puede ejecutar el paso 1
# (findUsersByIdSendTray) porque Hikari agota el connection-timeout (5000ms).
# El mensaje NO se procesa. Kafka reintentará el mensaje según la configuración
# de retry del consumer (default: 10 reintentos con backoff).
#
# Escenarios posibles post-recuperación:
#   a) Si Kafka reintenta ANTES de que expire max.poll.interval.ms (300s default)
#      → el mensaje se procesa normalmente → status = PROCESADO
#   b) Si max.poll.interval.ms expira → consumer group rebalance → el mensaje
#      se reasigna a otro consumer (o al mismo tras rejoin) → status = PROCESADO
#   c) Si el consumer agotó todos los reintentos → depende del error handler:
#      - Con DeadLetterPublishingRecoverer → mensaje va a DLT → status = EN_PROCESO
#      - Sin DLT → excepción loggeada → status = EN_PROCESO
#
# El criterio de éxito es:
#   - status ∈ {PROCESADO, ERROR} → el flujo se completó (pass)
#   - status == EN_PROCESO → el mensaje no fue procesado; se debe verificar si
#     quedó en un DLT, si el consumer lo reintentó, o si se perdió. Se registra
#     como INFO (no FAIL) para investigar el comportamiento del retry.

apply_network_policy "$NP_DIR/block-sqlserver.yaml"
sleep 80

kubectl exec -n "$NAMESPACE" deploy/"$APP_PRODUCER" -- \
    curl -s -X POST "$PRODUCER_URL/api/produce" \
    -H "Content-Type: application/json" \
    -d '{"action":"SEND","requestId":1003}'

log_info "Mensaje enviado durante bloqueo SQL. Esperando 30s..."
sleep 30

# Restaurar SQL Server
remove_network_policy "block-sqlserver"
log_info "SQL Server restaurado. Esperando procesamiento (retry de Kafka)..."
sleep 90

STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1003")

if [[ "$STATUS" == "PROCESADO" || "$STATUS" == "ERROR" ]]; then
    record_result "dim2" "F-sql-recovery-consistent" "PASS" "final_status=$STATUS"
    log_test "PASS: Estado final consistente ($STATUS)"
elif [[ "$STATUS" == "EN_PROCESO" ]]; then
    record_result "dim2" "F-sql-recovery-consistent" "INFO" "final_status=$STATUS"
    log_warn "INFO: Status sigue EN_PROCESO — verificar si Kafka reintentó o mensaje fue a DLT"
else
    record_result "dim2" "F-sql-recovery-consistent" "FAIL" "final_status=$STATUS"
    log_error "FAIL: Estado inesperado ($STATUS)"
fi

# ─── Resumen ───
echo ""
echo "============================================"
echo " RESULTADOS DIMENSIÓN 2"
echo "============================================"
column -t -s',' "$RESULTS_DIR/results.csv"
echo ""
echo "Resultados guardados en: $RESULTS_DIR/results.csv"
```

### 7.4 Suite completa (`chaos/scenarios/run-all.sh`)

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "╔══════════════════════════════════════════╗"
echo "║  NTLC RESILIENCE LAB — SUITE COMPLETA   ║"
echo "║  $(date -Iseconds)            ║"
echo "╚══════════════════════════════════════════╝"
echo ""

# Pre-checks
echo "Pre-checks..."
kubectl get namespace resilience-lab > /dev/null 2>&1 || {
    echo "ERROR: namespace 'resilience-lab' no existe"; exit 1
}

for app in lab-sync-service lab-async-consumer lab-async-producer lab-stub-service; do
    kubectl get deploy "$app" -n resilience-lab > /dev/null 2>&1 || {
        echo "ERROR: deployment '$app' no existe"; exit 1
    }
done
echo "Pre-checks OK"
echo ""

# Ejecutar dimensiones
bash "$SCRIPT_DIR/dim1-health-probes.sh"
echo ""
bash "$SCRIPT_DIR/dim1-scenario-keepalive.sh"
echo ""
bash "$SCRIPT_DIR/dim2-async-processing.sh"

echo ""
echo "Suite completa finalizada."
```

### 7.5 Makefile (comandos abreviados)

```makefile
.PHONY: infra-up infra-down secrets build push deploy test-dim1 test-keepalive test-dim2 test-all clean sql-reset

# ─── Infraestructura ───
infra-up:
	cd terraform/environments/lab && terraform init && terraform apply -auto-approve

infra-down:
	bash terraform/scripts/destroy-all.sh

# ─── Setup ───
secrets:
	bash scripts/create-secrets.sh

chaos-mesh:
	bash scripts/setup-chaos-mesh.sh

init-sql:
	bash scripts/init-sql.sh

# ─── Build ───
build:
	@for svc in lab-sync-service lab-async-consumer lab-async-producer lab-stub-service; do \
		echo "Building $$svc..."; \
		docker build -t $(ACR_LOGIN_SERVER)/$$svc:latest services/$$svc; \
	done

push:
	az acr login --name $(ACR_NAME)
	@for svc in lab-sync-service lab-async-consumer lab-async-producer lab-stub-service; do \
		docker push $(ACR_LOGIN_SERVER)/$$svc:latest; \
	done

# ─── Deploy ───
deploy:
	kubectl apply -k k8s/overlays/lab

# ─── Tests ───
test-dim1:
	bash chaos/scenarios/dim1-health-probes.sh

test-keepalive:
	bash chaos/scenarios/dim1-scenario-keepalive.sh

test-dim2:
	bash chaos/scenarios/dim2-async-processing.sh

test-all:
	bash chaos/scenarios/run-all.sh

# ─── Cleanup ───
sql-reset:
	kubectl exec -n resilience-lab deploy/lab-sql-runner -- \
		/opt/mssql-tools18/bin/sqlcmd -S $(SQL_HOST) -U $(SQL_USER) -P $(SQL_PASSWORD) \
		-d $(SQL_DB) -C -i /scripts/03-reset-data.sql

clean:
	kubectl delete -k k8s/overlays/lab --ignore-not-found
```

---

## 8. Métricas y criterios de éxito

### 8.1 Primera iteración — Resiliencia (actual)

| ID    | Métrica                                  | Criterio de éxito                       |
|-------|------------------------------------------|-----------------------------------------|
| R-01  | Readiness DOWN tras fallo Redis          | ≤ 50 segundos desde el bloqueo          |
| R-02  | Liveness UP durante fallo Redis          | 100% UP durante toda la ventana         |
| R-03  | Sin reinicios durante fallo Redis        | 0 restarts en ventana de observación    |
| R-04  | Recuperación readiness tras restaurar    | ≤ 60 segundos tras remover NetworkPolicy|
| R-05  | Readiness DOWN tras fallo SQL Server     | ≤ 80 segundos desde el bloqueo          |
| R-06  | Liveness UP durante fallo SQL Server     | 100% UP durante toda la ventana         |
| R-07  | Sin reinicios durante fallo SQL Server   | 0 restarts en ventana de observación    |
| R-08  | Consistencia de estado post-fallo        | statusCode ∈ {PROCESADO, ERROR}         |
| R-09  | Socket keep-alive detecta conexión rota  | ≤ 10s (tcp-user-timeout); requiere Chaos Mesh partition |
| R-10  | Pool Lettuce rechaza cuando saturado     | Error en ≤ max-wait (no hang infinito)  |

### 8.2 Visión de escalamiento futuro

| Fase   | Atributo        | Métricas a agregar                          |
|--------|-----------------|---------------------------------------------|
| Fase 2 | Rendimiento     | P50/P95/P99 latencia, throughput (req/s)    |
| Fase 3 | Escalabilidad   | Comportamiento bajo carga incremental (HPA) |
| Fase 4 | Disponibilidad  | Uptime durante rolling updates, node drain  |

### 8.3 Observabilidad — ServiceMonitor para Prometheus

Para que Prometheus scrape las métricas de aplicación (pool Lettuce, Hikari,
latencias Redis) se necesita un `ServiceMonitor` que apunte al endpoint de
Actuator.

**Pre-requisito**: Los MS ficticios deben incluir la dependencia
`micrometer-registry-prometheus` en el `pom.xml` y exponer
`/actuator/prometheus`.

```yaml
# monitoring/servicemonitor.yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: lab-services-monitor
  namespace: resilience-lab
  labels:
    release: kube-prometheus-stack   # Debe coincidir con el label del Helm release
spec:
  selector:
    matchLabels:
      metrics: enabled               # Label que deben tener los Services de los MS
  namespaceSelector:
    matchNames:
      - resilience-lab
  endpoints:
    - port: http
      path: /actuator/prometheus
      interval: 15s
```

Cada `Service` de los MS ficticios debe incluir el label `metrics: enabled` y
nombrar el puerto como `http`:

```yaml
# Ejemplo: k8s/base/lab-sync-service/service.yaml
apiVersion: v1
kind: Service
metadata:
  name: lab-sync-service
  namespace: resilience-lab
  labels:
    app: lab-sync-service
    metrics: enabled
spec:
  selector:
    app: lab-sync-service
  ports:
    - name: http
      port: 18080
      targetPort: 18080
```

**Métricas útiles para resiliencia**:
- `lettuce_command_completion_seconds` — latencia de comandos Redis
- `hikaricp_connections_active` — conexiones activas de Hikari
- `hikaricp_connections_timeout_total` — timeouts del pool
- `spring_kafka_listener_seconds` — latencia del consumer Kafka
- `http_server_requests_seconds` — latencia de endpoints HTTP

### 8.4 Reporte de resultados

Cada ejecución genera un archivo CSV en `test-results/YYYYMMDD-HHMMSS/results.csv`:

```
test_name,scenario,result,timestamp,details
dim1,A-sync-liveness,PASS,2026-06-15T10:30:00-05:00,
dim1,A-sync-readiness,PASS,2026-06-15T10:30:05-05:00,
dim1,B-sync-readiness-down,PASS,2026-06-15T10:31:50-05:00,
dim1,B-sync-liveness-up,PASS,2026-06-15T10:32:00-05:00,
...
```

---

## 9. Integración con el ciclo de desarrollo

### 9.1 Flujo de trabajo propuesto

```
┌─────────────────────────────────────────────────────────┐
│                  Ciclo del Squad                        │
│                                                         │
│  1. Desarrollador modifica configuración de resiliencia │
│     en un MS real (e.g., cambia pool Lettuce)           │
│                                                         │
│  2. Replica la configuración en el MS ficticio          │
│     correspondiente del laboratorio                     │
│                                                         │
│  3. Ejecuta `make test-all` en el lab                   │
│                                                         │
│  4. Revisa resultados CSV y valida criterios R-01..R-10 │
│                                                         │
│  5. Si pasa → aplica cambio en DEV del banco            │
│     Si falla → ajusta configuración y vuelve a paso 2  │
│                                                         │
│  6. En DEV ejecuta los scripts de prueba originales     │
│     (Dimensión 1) contra el MS real                     │
│                                                         │
│  7. Promueve a CERT → PROD con evidencia del lab + DEV  │
└─────────────────────────────────────────────────────────┘
```

### 9.2 CI con GitHub Actions

```yaml
# .github/workflows/lab-ci.yaml
name: Resilience Lab CI

on:
  push:
    branches: [main]
    paths:
      - 'services/**'
      - 'k8s/**'
      - 'terraform/**'
  pull_request:
    branches: [main]

jobs:
  lint-terraform:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - run: terraform fmt -check -recursive terraform/
      - run: terraform validate terraform/environments/lab/

  build-services:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        service:
          - lab-sync-service
          - lab-async-consumer
          - lab-async-producer
          - lab-stub-service
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - name: Build ${{ matrix.service }}
        run: cd services/${{ matrix.service }} && mvn package -DskipTests -B

  # El job de pruebas de resiliencia se ejecuta manualmente (no en cada PR)
  # porque requiere infraestructura Azure
  resilience-tests:
    runs-on: ubuntu-latest
    if: github.event_name == 'workflow_dispatch'
    needs: [build-services]
    steps:
      - uses: actions/checkout@v4
      - uses: azure/login@v2
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS }}
      - uses: azure/aks-set-context@v4
        with:
          resource-group: rg-ntlc-resilience-lab
          cluster-name: aks-ntlc-resilience-lab
      - name: Run resilience suite
        run: make test-all
      - uses: actions/upload-artifact@v4
        with:
          name: test-results
          path: test-results/
```

### 9.3 Decisión sobre FluxCD vs kubectl apply

El ambiente DEV real del banco usa **FluxCD** para GitOps. Para el laboratorio:

**Decisión: `kubectl apply -k` (Kustomize directo) en la primera iteración.**

Justificación:
- El lab es un ambiente efímero: se levanta y destruye frecuentemente para
  ahorrar créditos. FluxCD requiere un cluster permanente con el controller
  corriendo para que tenga sentido.
- El equipo necesita control explícito sobre cuándo se aplican cambios (e.g.,
  `make deploy`) en lugar de reconciliación automática.
- Kustomize se usa de todas formas para los overlays — FluxCD solo agregaría
  la capa de reconciliación automática encima.

**Evolución futura**: Si el laboratorio escala a un ambiente permanente (Fase 2+
de rendimiento/escalabilidad), se puede agregar FluxCD para replicar el
patrón de deployment del banco y validar también el flujo GitOps.

### 9.4 Gestión de costos (créditos gratuitos)

**Política recomendada**:
- Levantar infra solo cuando se va a usar: `make infra-up`
- Destruir infra al terminar la sesión: `make infra-down`
- AKS es el recurso más costoso — destruirlo cuando no se usa
- Redis Basic y SQL Basic tienen costo bajo incluso si quedan encendidos
- Agregar tag `auto-shutdown: true` para scripts de limpieza periódica

---

## 10. Estimación de costos

Costos mensuales estimados asumiendo **uso intermitente** (8 horas/día, 5
días/semana = ~170 horas/mes de 730 totales):

| Recurso                    | SKU         | Costo/hora   | Costo/mes (170h) | Costo/mes (24/7) |
|----------------------------|-------------|-------------|-------------------|-------------------|
| AKS (2x Standard_B2s)     | B2s         | ~$0.083     | ~$14.20           | ~$60.60           |
| Azure Cache for Redis      | Basic C0    | ~$0.022     | ~$3.70            | ~$16.00           |
| Azure SQL Database         | Basic 5 DTU | ~$0.007     | ~$1.20            | ~$4.90            |
| Azure Event Hub            | Standard 1 TU | ~$0.030   | ~$5.10            | ~$22.00           |
| Container Registry         | Basic       | ~$0.007     | —                 | ~$5.00            |
| Log Analytics              | Free        | $0          | $0                | $0                |
| Storage (tfstate)          | Standard    | ~$0.001     | —                 | ~$0.50            |
| **Total estimado**         |             |             | **~$24.20**       | **~$109.00**      |

**Con créditos gratuitos de Azure ($200)**: el laboratorio puede funcionar
~8 meses en uso intermitente, o ~1.8 meses en 24/7. Si se destruye la infra
cuando no se usa (recomendado), los créditos rinden significativamente más.

> Nota: Los precios son estimaciones de referencia y pueden variar según la
> región y las tarifas vigentes de Azure.

---

## 11. Fases de implementación

### Fase 0 — Setup inicial
- [ ] Crear cuenta Azure con créditos gratuitos
- [ ] Crear repositorio `ntlc-resilience-lab`
- [ ] Configurar Terraform backend (Storage Account)
- [ ] Escribir módulos Terraform (AKS, Redis, SQL, Event Hub Standard, ACR, monitoring)
- [ ] Ejecutar `terraform apply` y verificar que todos los recursos están operativos
- [ ] Ejecutar `scripts/create-secrets.sh` para crear los secretos en Kubernetes
- [ ] Verificar role assignment AcrPull (AKS → ACR) y firewall de SQL Server

### Fase 1 — Microservicios ficticios
- [ ] Crear `lab-sync-service` con configuración de resiliencia completa
- [ ] Crear `lab-stub-service` con endpoints mock configurables
- [ ] Crear `lab-async-consumer` con Redis + SQL Server + Kafka
- [ ] Crear `lab-async-producer` como inyector de mensajes
- [ ] Crear `lab-sql-runner` (pod utilitario con mssql-tools18)
- [ ] Agregar dependencia `micrometer-registry-prometheus` a todos los MS
- [ ] Build Docker, push a ACR, deploy a AKS con `kubectl apply -k`
- [ ] Verificar conectividad: MS → Redis, MS → SQL, MS → Kafka, MS → stub

### Fase 2 — Datos, NetworkPolicies y Chaos Mesh
- [ ] Ejecutar scripts SQL (schema + seed data) via `lab-sql-runner`
- [ ] Crear y probar Calico NetworkPolicies individuales (bloqueo Redis, SQL, Kafka)
- [ ] Verificar que cada bloqueo es selectivo (no afecta kubelet ni DNS)
- [ ] Instalar Chaos Mesh con Helm (`scripts/setup-chaos-mesh.sh`)
- [ ] Probar experimento `redis-partition.yaml` (simula Live Migration)

### Fase 3 — Automatización de pruebas
- [ ] Implementar `common.sh` con funciones compartidas (sql_query, Calico cleanup)
- [ ] Implementar y ejecutar `dim1-health-probes.sh` (escenarios A, B, C)
- [ ] Implementar y ejecutar `dim1-scenario-keepalive.sh` (R-09 con Chaos Mesh)
- [ ] Implementar y ejecutar `dim2-async-processing.sh` (escenarios D, E, F)
- [ ] Validar que todos los criterios R-01 a R-10 se cumplen
- [ ] Implementar `run-all.sh` como suite completa

### Fase 4 — Observabilidad y documentación
- [ ] Instalar kube-prometheus-stack (Prometheus + Grafana) con Helm
- [ ] Aplicar `ServiceMonitor` para scrape de `/actuator/prometheus`
- [ ] Crear dashboard Grafana para métricas de resiliencia (pool, latencia, timeouts)
- [ ] Escribir docs: setup-guide, architecture, scenarios, runbook
- [ ] Configurar CI con GitHub Actions

### Fase 5 — Validación y transferencia
- [ ] Ejecutar suite completa end-to-end
- [ ] Documentar resultados y compararlos con pruebas en DEV real
- [ ] Sesión de knowledge transfer con el Squad
- [ ] Definir ownership y cadencia de ejecución

---

*Plan creado para PBOW-531 / PBOW-2124 — Squad Plataforma Office Banking Web*
*Autor: James Steven Montealegre Gutierrez — Globant*
