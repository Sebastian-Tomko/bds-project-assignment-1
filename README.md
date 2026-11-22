# BDS Project Assignment 1 – Database Design, SQL and Security

**FitHub** – a database for a chain of fitness centres (members, memberships and
payments, group classes and bookings, visits, staff, equipment and maintenance).

* Course: BPC-BDS Database Systems
* Author: Sebastian Dusan Tomko
* DBMS: PostgreSQL 16/17 (primary), MySQL 8.0.16+ / MariaDB 10.6+ (alternative)

## Repository structure

| Path | Content |
|---|---|
| `ddl_postgresql.sql` | Part 1 – PostgreSQL schema: 23 tables in `public` (re-runnable) |
| `dml_postgresql.sql` | Part 1 – PostgreSQL sample data (1 609 rows, dates relative to today) |
| `ddl_alternative.sql` | Part 1 – schema for MySQL 8 / MariaDB |
| `dml_alternative.sql` | Part 1 – the same data for MySQL 8 / MariaDB |
| `part2_sql_queries.sql` | Part 2, Subpart A – requirements 1–23 (queries, constraints, indexes, function, trigger, procedure, views) |
| `part2_security.sql` | Part 2, Subpart B – requirements 24–29a step 1 (schema `bds`, roles and column privileges, pgcrypto, RLS, loading pgAudit) |
| `part2_security_after_restart.sql` | Part 2, Subpart B – requirements 29a step 2 – 31 (pgAudit, audit trigger, ALTER SYSTEM hardening, tablespace); run after a server restart |
| `docker-compose.yml`, `docker/postgres/Dockerfile`, `docker/pgadmin-servers.json` | local environment: PostgreSQL 17 + pgAudit + pgAdmin 4 |
| `config/pg_hba.conf` | requirement 28 – client authentication rules (example for a Linux server, do not copy into the container) |
| `config/postgresql_pgtune.conf` | requirement 32 – PGTune configuration (PG 17, Linux, web, 32 GB, 4 CPU, 150 conn., HDD) |
| `diagrams/erd.png` (`.svg`, `.dot`) | ERD in Crow's Foot notation |
| `diagrams/use_case_diagram.png` (`.svg`) | UML use-case diagram |
| `diagrams/system_context_diagram.png` (`.svg`) | system context diagram |
| `docs/documentation.md` | full documentation (Section 1 + Section 2) in Markdown, readable directly in GitLab |
| `docs/screenshots/` | screenshots of the execution in pgAdmin, PowerShell and MySQL (used in the documentation) |
| `docs/bds-project-assignment-1.docx` | the same documentation as an editable Word file (source of the PDF) |
| `bds-project-assignment-1.pdf` | **final documentation** - title page, Section 1 and Section 2 |

## How to run with Docker (recommended)

`docker-compose.yml` starts PostgreSQL 17 with the pgAudit extension (image built from
`docker/postgres/Dockerfile`) and pgAdmin 4. The project folder is mounted read-only as
`/project` in both containers; the tablespace directory and a custom data directory
(`PGDATA=/data/postgres/pgdata`, requirement 31) are prepared automatically.

```bash
docker compose up -d --build               # first start builds the PostgreSQL image
docker compose ps                          # bds-postgres must be "healthy"
```

* **pgAdmin**: <http://localhost:5050> - no login; the server *BDS → FitHub PostgreSQL 17*
  is pre-registered (password `postgres`). Scripts: *Query Tool → Open File → /project/…*
* **psql**: `docker exec -it bds-postgres psql -U postgres`
* **from the host** (DBeaver, IntelliJ, …): `localhost:5433`, user `postgres`, password `postgres`

Execute all scripts from the command line (PowerShell / cmd / bash):

```bash
docker exec -it bds-postgres psql -U postgres -c "CREATE DATABASE fitness_centre WITH ENCODING 'UTF8' TEMPLATE template0;"
docker exec -it bds-postgres psql -U postgres -d fitness_centre -v ON_ERROR_STOP=1 -f /project/ddl_postgresql.sql
docker exec -it bds-postgres psql -U postgres -d fitness_centre -v ON_ERROR_STOP=1 -f /project/dml_postgresql.sql
docker exec -it bds-postgres psql -U postgres -d fitness_centre -v ON_ERROR_STOP=1 -f /project/part2_sql_queries.sql
docker exec -it bds-postgres psql -U postgres -d fitness_centre -v ON_ERROR_STOP=1 -f /project/part2_security.sql
docker compose restart postgres            # loads pgaudit (shared_preload_libraries, REQ 29a)
docker exec -it bds-postgres psql -U postgres -d fitness_centre -v ON_ERROR_STOP=1 -f /project/part2_security_after_restart.sql
docker compose logs postgres | Select-String "AUDIT"     # pgAudit records (bash: | grep AUDIT)
docker compose restart postgres            # applies logging_collector (REQ 30, restart required)
```

Stop with `docker compose down` (data are kept), start completely from scratch with
`docker compose down -v` (deletes the volumes = database, tablespace, pgAdmin settings).

## How to run without Docker

PostgreSQL (psql or the pgAdmin Query Tool):

```bash
psql -U postgres -c "CREATE DATABASE fitness_centre WITH ENCODING 'UTF8' TEMPLATE template0;"
psql -U postgres -d fitness_centre -f ddl_postgresql.sql
psql -U postgres -d fitness_centre -f dml_postgresql.sql
psql -U postgres -d fitness_centre -f part2_sql_queries.sql
# tablespace directory for requirement 31 (Linux):
sudo mkdir -p /data/pg_tablespaces/archive && sudo chown postgres:postgres /data/pg_tablespaces/archive
sudo apt install postgresql-17-pgaudit          # requirement 29a
psql -U postgres -d fitness_centre -f part2_security.sql
sudo systemctl restart postgresql               # loads pgaudit
psql -U postgres -d fitness_centre -f part2_security_after_restart.sql
```

* `part2_security.sql` runs as superuser `postgres` and must follow `part2_sql_queries.sql`
  (it moves the objects created there into schema `bds`); `part2_security_after_restart.sql`
  must follow a server restart, because pgAudit is loaded only at server start.
* `ALTER SYSTEM` and `CREATE TABLESPACE` cannot run inside a transaction – in pgAdmin keep
  auto-commit on and run them one by one.
* On Windows change the tablespace location, e.g. `LOCATION 'C:/pg_tablespaces/archive'`.
* To start again from scratch: `DROP DATABASE fitness_centre WITH (FORCE); DROP TABLESPACE archive_space;
  DROP ROLE "bds-app", "bds-script";` (drop the roles after the database).

MySQL / MariaDB:

```bash
mysql -u root -p < ddl_alternative.sql
mysql -u root -p fitness_centre < dml_alternative.sql
```

## Notes

* All demo user accounts share the password `FitHub2026!` (stored as bcrypt hashes).
  Demo passwords of `bds-app` / `bds-script` and the encryption key in `part2_security.sql`
  must be changed for any real use.
* Sample data for memberships, payments, sessions, bookings and check-ins are written relative
  to `CURRENT_DATE`, so the time-based queries (last 36 hours, previous month) always return rows.
