SA_PASSWORD ?= Lab@ResilienceTest2024

.PHONY: up down build logs ps test-dim1 test-dim2 test-all sql-reset

# ─── Docker Compose ─────────────────────────────────────────

up:
	docker compose up -d --build

down:
	docker compose down -v

build:
	docker compose build

logs:
	docker compose logs -f

ps:
	docker compose ps

# ─── Tests ──────────────────────────────────────────────────

test-dim1:
	bash local/dim1-health-probes.sh

test-dim2:
	bash local/dim2-async-processing.sh

test-all:
	bash local/run-all.sh

# ─── Utilities ──────────────────────────────────────────────

sql-reset:
	docker exec lab-sqlserver /opt/mssql-tools18/bin/sqlcmd \
		-S localhost -U sa -P "$${SA_PASSWORD}" \
		-d master -C -i /dev/stdin < sql/03-reset-data.sql
