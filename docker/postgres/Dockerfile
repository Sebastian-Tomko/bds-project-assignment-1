# PostgreSQL 17 with the pgAudit extension (REQ 29a)
# The official image already contains the PostgreSQL apt repository
# (apt.postgresql.org), which provides postgresql-<major>-pgaudit.
FROM postgres:17

RUN apt-get update \
 && apt-get install -y --no-install-recommends "postgresql-${PG_MAJOR}-pgaudit" \
 && rm -rf /var/lib/apt/lists/*
