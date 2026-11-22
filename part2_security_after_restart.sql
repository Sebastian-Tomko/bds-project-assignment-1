-- =====================================================================
--  BDS Project Assignment 1 - Part 2, Subpart B: Security  (requirements 29-31)
--  File : part2_security_after_restart.sql
--  Run  : as superuser postgres AFTER part2_security.sql AND a server restart
--         (docker compose restart postgres)
--         psql -U postgres -d fitness_centre -v ON_ERROR_STOP=1 -f part2_security_after_restart.sql
--  NOTE  Statements marked [run separately] (ALTER SYSTEM, CREATE TABLESPACE)
--        can not run inside a transaction block - in pgAdmin run them one by one.
-- =====================================================================

SET client_encoding = 'UTF8';
SET search_path = bds, public;

-- =====================================================================
-- REQ 29a-2  pgAudit - enable and demonstrate (step 2 of 2)
-- =====================================================================
-- the library is loaded now
SHOW shared_preload_libraries;

CREATE EXTENSION IF NOT EXISTS pgaudit WITH SCHEMA public;

-- audit class WRITE (INSERT, UPDATE, DELETE, TRUNCATE, COPY) and DDL
-- [run separately]
ALTER SYSTEM SET pgaudit.log = 'write, ddl';
-- [run separately]
ALTER SYSTEM SET pgaudit.log_relation = on;     -- one record per touched table
-- [run separately]
ALTER SYSTEM SET pgaudit.log_parameter = on;    -- values of bind parameters
SELECT pg_reload_conf();                        -- pgaudit.* do not need a restart

SELECT name, setting, source
FROM pg_settings
WHERE name LIKE 'pgaudit.%' AND name IN ('pgaudit.log', 'pgaudit.log_relation', 'pgaudit.log_parameter');

-- sample statements - each one produces an AUDIT record in the server log
CREATE TABLE bds.pgaudit_demo (                                  -- DDL
    demo_id  INTEGER PRIMARY KEY,
    note     VARCHAR(50)
);
INSERT INTO bds.pgaudit_demo VALUES (1, 'inserted');              -- WRITE
UPDATE bds.pgaudit_demo SET note = 'updated' WHERE demo_id = 1;   -- WRITE
UPDATE bds.membership_plan SET description = description          -- WRITE on a real table
WHERE name = 'Student Monthly';
DELETE FROM bds.pgaudit_demo WHERE demo_id = 1;                   -- WRITE
SELECT COUNT(*) FROM bds.member;                                  -- READ: NOT audited (class not enabled)
DROP TABLE bds.pgaudit_demo;                                      -- DDL

-- The records are in the SERVER LOG, not in any table. Show them with:
--   docker compose logs postgres | Select-String "AUDIT"          (PowerShell)
--   docker compose logs postgres | grep AUDIT                     (bash)
-- Example:
--   LOG:  AUDIT: SESSION,1,1,DDL,CREATE TABLE,TABLE,bds.pgaudit_demo,"CREATE TABLE bds.pgaudit_demo (...)",<none>
--   LOG:  AUDIT: SESSION,2,1,WRITE,INSERT,TABLE,bds.pgaudit_demo,"INSERT INTO bds.pgaudit_demo VALUES (1, 'inserted')",<none>
-- After REQ 30 (logging_collector = on + restart) the log is written into
-- files in $PGDATA/log instead:
--   docker exec bds-postgres sh -c "grep -h AUDIT /data/postgres/pgdata/log/*.log"

-- pgAudit does NOT fill any table - there is no table with these records:
SELECT COUNT(*) AS pgaudit_tables
FROM pg_tables
WHERE tablename ILIKE '%audit%' AND schemaname NOT IN ('pg_catalog', 'information_schema');

-- =====================================================================
-- REQ 29b  Trigger-based auditing (audit table)
-- =====================================================================
CREATE TABLE bds.audit_log (
    audit_id        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name      VARCHAR(63)  NOT NULL,
    operation       VARCHAR(6)   NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    record_id       VARCHAR(40),
    db_user         VARCHAR(63)  NOT NULL,                 -- role that executed the statement (current_user)
    login_user      VARCHAR(63)  NOT NULL,                 -- role used to log in (session_user)
    app_user        VARCHAR(63),                           -- user of the application, if provided
    client_address  INET,
    changed_at      TIMESTAMP    NOT NULL DEFAULT clock_timestamp(),
    transaction_id  BIGINT       NOT NULL DEFAULT txid_current(),
    old_values      JSONB,
    new_values      JSONB,
    changed_columns JSONB                                  -- UPDATE only: new values of changed columns
);

CREATE INDEX idx_audit_log_table_time ON bds.audit_log (table_name, changed_at);

-- append-only for the application: it may write audit rows (through the
-- trigger) but never read, change or delete them
REVOKE ALL ON bds.audit_log FROM "bds-app", "bds-script";
GRANT INSERT ON bds.audit_log TO "bds-app";

CREATE OR REPLACE FUNCTION bds.fn_audit_row_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = bds, pg_catalog        -- SECURITY INVOKER: current_user = real executor
AS $$
DECLARE
    v_old  JSONB;
    v_new  JSONB;
    v_diff JSONB;
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN v_old := to_jsonb(OLD); END IF;
    IF TG_OP IN ('INSERT', 'UPDATE') THEN v_new := to_jsonb(NEW); END IF;

    IF TG_OP = 'UPDATE' THEN
        SELECT jsonb_object_agg(n.key, n.value) INTO v_diff
        FROM jsonb_each(v_new) n
        WHERE v_old -> n.key IS DISTINCT FROM n.value;
        IF v_diff IS NULL THEN                 -- nothing really changed
            RETURN NEW;
        END IF;
    END IF;

    INSERT INTO audit_log (table_name, operation, record_id, db_user, login_user, app_user,
                           client_address, old_values, new_values, changed_columns)
    VALUES (TG_TABLE_NAME, TG_OP, COALESCE(v_new, v_old) ->> TG_ARGV[0], current_user, session_user,
            NULLIF(current_setting('bds.app_user', TRUE), ''), inet_client_addr(),
            v_old, v_new, v_diff);

    RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE TRIGGER trg_audit_employee
    AFTER INSERT OR UPDATE OR DELETE ON bds.employee
    FOR EACH ROW EXECUTE FUNCTION bds.fn_audit_row_change('employee_id');
CREATE TRIGGER trg_audit_payment
    AFTER INSERT OR UPDATE OR DELETE ON bds.payment
    FOR EACH ROW EXECUTE FUNCTION bds.fn_audit_row_change('payment_id');
CREATE TRIGGER trg_audit_membership
    AFTER INSERT OR UPDATE OR DELETE ON bds.membership
    FOR EACH ROW EXECUTE FUNCTION bds.fn_audit_row_change('membership_id');
CREATE TRIGGER trg_audit_user_account
    AFTER INSERT OR UPDATE OR DELETE ON bds.user_account
    FOR EACH ROW EXECUTE FUNCTION bds.fn_audit_row_change('user_account_id');

-- demonstration: salary raise (HR), new payment (reception app), deleted payment
SET bds.app_user = 'hr.konecny';
UPDATE bds.employee SET salary = salary + 2000 WHERE employee_id = 5;

SET ROLE "bds-app";
SET bds.app_user = 'reception.mach';
INSERT INTO bds.payment (membership_id, payment_method_id, amount, paid_at, transaction_reference)
VALUES (1, 2, 690.00, LOCALTIMESTAMP(0), 'TX-DEMO-0001');
UPDATE bds.membership SET auto_renew = TRUE WHERE membership_id = 1;
RESET ROLE;

SET bds.app_user = 'admin.konecny';
DELETE FROM bds.payment WHERE transaction_reference = 'TX-DEMO-0001';
RESET bds.app_user;

SELECT audit_id, table_name, operation, record_id, db_user, login_user, app_user, changed_at,
       changed_columns, old_values ->> 'amount' AS old_amount, new_values ->> 'amount' AS new_amount
FROM bds.audit_log
ORDER BY audit_id;

-- =====================================================================
-- REQ 30  Security hardening parameters (written to postgresql.auto.conf)
--         [run separately - ALTER SYSTEM is not allowed in a transaction block]
-- =====================================================================
-- 30a logging
ALTER SYSTEM SET log_destination = 'stderr';
ALTER SYSTEM SET logging_collector = on;                         -- restart required
ALTER SYSTEM SET log_filename = 'postgresql-%Y-%m-%d_%H%M%S.log';
ALTER SYSTEM SET log_file_mode = '0640';
ALTER SYSTEM SET log_truncate_on_rotation = off;
ALTER SYSTEM SET log_min_messages = 'warning';
ALTER SYSTEM SET log_min_error_statement = 'error';
ALTER SYSTEM SET log_connections = on;
ALTER SYSTEM SET log_disconnections = on;
ALTER SYSTEM SET log_statement = 'ddl';

-- 30b encryption in transit (certificate files must exist in the data directory,
--     see the documentation for the openssl commands)
-- ALTER SYSTEM SET ssl = on;
-- ALTER SYSTEM SET ssl_cert_file = 'server.crt';
-- ALTER SYSTEM SET ssl_key_file = 'server.key';
-- ALTER SYSTEM SET ssl_min_protocol_version = 'TLSv1.2';
-- ALTER SYSTEM SET password_encryption = 'scram-sha-256';

SELECT pg_reload_conf();

-- check 1: what ALTER SYSTEM wrote into postgresql.auto.conf and whether it was applied
SELECT name, setting, applied, error
FROM pg_file_settings
WHERE sourcefile LIKE '%postgresql.auto.conf'
ORDER BY seqno;

-- check 2 (run in a new session after the reload): active value and pending restart
SELECT name, setting, pending_restart
FROM pg_settings
WHERE name IN ('log_destination', 'logging_collector', 'log_filename', 'log_file_mode',
               'log_truncate_on_rotation', 'log_min_messages', 'log_min_error_statement',
               'log_connections', 'log_disconnections', 'log_statement', 'ssl')
ORDER BY name;

-- SSL status of the current connection (after SSL has been enabled)
SELECT pid, ssl, version, cipher, bits
FROM pg_stat_ssl
WHERE pid = pg_backend_pid();

-- =====================================================================
-- REQ 31  Data directory and tablespaces
-- =====================================================================
SHOW data_directory;
SHOW config_file;

-- Tablespace for cold data on a cheaper, larger volume.
-- The directory must exist, be empty and be owned by the postgres OS user:
--   sudo mkdir -p /data/pg_tablespaces/archive && sudo chown postgres:postgres /data/pg_tablespaces/archive
--   [psql/pgAdmin: run separately - CREATE TABLESPACE is not allowed in a transaction]
CREATE TABLESPACE archive_space LOCATION '/data/pg_tablespaces/archive';

-- archive table for old check-ins, stored in that tablespace
-- (production policy: older than 1 year; the sample data cover only the last
--  30 days, therefore the demo archives visits older than 28 days)
CREATE TABLE bds.check_in_archive (LIKE bds.check_in INCLUDING ALL) TABLESPACE archive_space;

WITH moved AS (
    DELETE FROM bds.check_in
    WHERE checked_in_at < CURRENT_DATE - INTERVAL '28 days'
    RETURNING *
)
INSERT INTO bds.check_in_archive SELECT * FROM moved;

SELECT spcname AS tablespace, pg_tablespace_location(oid) AS location,
       pg_size_pretty(pg_tablespace_size(oid)) AS size
FROM pg_tablespace;

SELECT tablename, COALESCE(tablespace, '(default: pg_default)') AS tablespace
FROM pg_tables
WHERE schemaname = 'bds' AND tablename IN ('check_in', 'check_in_archive');
