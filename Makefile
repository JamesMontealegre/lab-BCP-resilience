ACR_NAME ?= acrntlcresiliencelab
ACR_LOGIN_SERVER ?= $(ACR_NAME).azurecr.io
SQL_HOST ?= sql-ntlc-resilience-lab.database.windows.net
SQL_DB ?= ntlc-resilience-lab-db
SQL_USER ?= labadmin
SQL_PASSWORD ?=

.PHONY: infra-up infra-down secrets chaos-mesh init-sql build push deploy \
        test-dim1 test-keepalive test-dim2 test-all sql-reset clean \
        local-up local-down local-build local-logs local-test-dim1 local-test-dim2 \
        local-test-all local-sql-reset local-ps

# --- Infraestructura ---
infra-up:
	cd terraform/environments/lab && terraform init && terraform apply -auto-approve

infra-down:
	bash terraform/scripts/destroy-all.sh

# --- Setup ---
secrets:
	bash scripts/create-secrets.sh

chaos-mesh:
	bash scripts/setup-chaos-mesh.sh

init-sql:
	bash scripts/init-sql.sh

# --- Build ---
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

# --- Deploy ---
deploy:
	kubectl apply -k k8s/overlays/lab

# --- Tests ---
test-dim1:
	bash chaos/scenarios/dim1-health-probes.sh

test-keepalive:
	bash chaos/scenarios/dim1-scenario-keepalive.sh

test-dim2:
	bash chaos/scenarios/dim2-async-processing.sh

test-all:
	bash chaos/scenarios/run-all.sh

# --- Cleanup ---
sql-reset:
	kubectl exec -n resilience-lab deploy/lab-sql-runner -- \
		/opt/mssql-tools18/bin/sqlcmd -S $(SQL_HOST) -U $(SQL_USER) -P $(SQL_PASSWORD) \
		-d $(SQL_DB) -C -i /scripts/03-reset-data.sql

clean:
	kubectl delete -k k8s/overlays/lab --ignore-not-found

# ═══════════════════════════════════════════════════════════════
# LOCAL (Docker Compose) — sin Azure, sin costos
# ═══════════════════════════════════════════════════════════════

local-up:
	docker compose up -d --build

local-down:
	docker compose down -v

local-build:
	docker compose build

local-logs:
	docker compose logs -f

local-ps:
	docker compose ps

local-test-dim1:
	bash local/dim1-health-probes.sh

local-test-dim2:
	bash local/dim2-async-processing.sh

local-test-all:
	bash local/run-all.sh

local-sql-reset:
	docker exec lab-sqlserver /opt/mssql-tools18/bin/sqlcmd \
		-S localhost -U sa -P "$${SA_PASSWORD:-Lab@ResilienceTest2024}" \
		-d master -C -i /dev/stdin < sql/03-reset-data.sql
