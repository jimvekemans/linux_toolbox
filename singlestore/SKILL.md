---
name: singlestore
description: Connection details and how-to for the user's LOCAL SingleStore instance (Docker container "singlestore"). Use whenever the user says "connect to singlestore", "use singlestore", "run on singlestore", "query singlestore", "load into singlestore", "test against singlestore", or otherwise wants SQL/data work executed on SingleStore (a.k.a. SingleStoreDB / MemSQL) without naming a different host.
---

# Local SingleStore

The user runs SingleStore locally in Docker. It does **not** start on boot — start it on demand.

## Reference

| Item | Value |
|---|---|
| Compose file | `~/singlestore/docker-compose.yml` |
| Container | `singlestore` (image `ghcr.io/singlestore-labs/singlestoredb-dev:latest`) |
| Data volume | Docker named volume `singlestore-data` → `/data` in the container |
| Host / port | `127.0.0.1:3306` (MySQL wire protocol) |
| User | `root` |
| Password | `SINGLESTORE_ROOT_PASSWORD` in `~/singlestore/.env` (never echo it to the user or into committed files) |
| Studio UI | http://localhost:8080 |
| Data API (HTTP) | http://localhost:9000/api/v2/query/rows (basic auth root:password) |
| SQLAlchemy URL | `singlestoredb://root:<password>@127.0.0.1:3306/<db>` (or `mysql+pymysql://...`) |

## Before running anything

1. Check it is running and healthy:
   ```bash
   docker inspect -f '{{.State.Status}} {{.State.Health.Status}}' singlestore
   ```
2. If not running, start it and wait for `healthy` (~30–60 s):
   ```bash
   docker compose -f ~/singlestore/docker-compose.yml up -d
   until [ "$(docker inspect -f '{{.State.Health.Status}}' singlestore)" = healthy ]; do sleep 3; done
   ```
   Keep `restart: "no"` in the compose file — the user does not want it starting at boot.

## Running SQL

No MySQL/SingleStore client is installed on the host; use the client inside the container. The user's shell is fish, so run these via bash:

```bash
bash -c 'source ~/singlestore/.env; docker exec -i singlestore singlestore -uroot -p"$SINGLESTORE_ROOT_PASSWORD" -e "SHOW DATABASES;"'
```

Run a SQL file: `... docker exec -i singlestore singlestore -uroot -p"$SINGLESTORE_ROOT_PASSWORD" mydb < script.sql`

Or over HTTP:

```bash
bash -c 'source ~/singlestore/.env; curl -s -u root:"$SINGLESTORE_ROOT_PASSWORD" -H "Content-Type: application/json" -d "{\"sql\":\"select 1\",\"database\":\"mydb\"}" http://localhost:9000/api/v2/query/rows'
```

From Python, `pip install singlestoredb` (or `pymysql`) and read the password from `~/singlestore/.env`. For dbt, use the `dbt-singlestore` adapter with host 127.0.0.1, port 3306, user root.

## Housekeeping

- Stop (keeps data): `docker compose -f ~/singlestore/docker-compose.yml stop`
- Logs: `docker logs singlestore --tail 100`
- Data persists in volume `singlestore-data`. Never run `docker compose down -v` or `docker volume rm singlestore-data` without explicit confirmation — that wipes all databases.
