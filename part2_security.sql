-- =====================================================================
--  BDS Project Assignment 1 - Part 2, Subpart B: Security  (requirements 24-29a)
--  Database : fitness_centre (PostgreSQL 17 with pgAudit, see docker-compose.yml)
--  Run as   : superuser postgres, AFTER part2_sql_queries.sql
--             psql -U postgres -d fitness_centre -v ON_ERROR_STOP=1 -f part2_security.sql
--  Then     : restart the server (docker compose restart postgres) and continue
--             with part2_security_after_restart.sql (requirements 29-31)
--
--  NOTE  Statements marked [run separately] (ALTER SYSTEM) can not run inside
--        a transaction block. In pgAdmin select and execute them one by one.
--  NOTE  Replace the demo passwords and the encryption key before any real use.
-- =====================================================================

SET client_encoding = 'UTF8';

-- =====================================================================
-- REQ 24  Dedicated schema "bds" instead of "public"
-- =====================================================================
CREATE SCHEMA IF NOT EXISTS bds AUTHORIZATION postgres;

-- 24a Move all application objects (tables with their data, identity
--     sequences, indexes and constraints, views, materialized views,
--     functions, procedures) from public to bds. Objects that belong to an
--     extension (unaccent) stay where the extension lives.
DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN
        SELECT c.relname,
               CASE c.relkind WHEN 'v' THEN 'VIEW'
                              WHEN 'm' THEN 'MATERIALIZED VIEW'
                              ELSE 'TABLE' END AS kind
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public'
          AND c.relkind IN ('r', 'p', 'v', 'm')
          AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = c.oid AND d.deptype = 'e')
    LOOP
        EXECUTE format('ALTER %s public.%I SET SCHEMA bds', r.kind, r.relname);
        RAISE NOTICE 'moved % public.% -> bds', lower(r.kind), r.relname;
    END LOOP;

    FOR r IN
        SELECT p.proname, pg_get_function_identity_arguments(p.oid) AS args,
               CASE p.prokind WHEN 'p' THEN 'PROCEDURE' ELSE 'FUNCTION' END AS kind
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = p.oid AND d.deptype = 'e')
    LOOP
        EXECUTE format('ALTER %s public.%I(%s) SET SCHEMA bds', r.kind, r.proname, r.args);
        RAISE NOTICE 'moved % public.%(%) -> bds', lower(r.kind), r.proname, r.args;
    END LOOP;
END $$;

-- routines with a fixed search_path must now look into bds (also protects
-- SECURITY DEFINER functions against search_path hijacking)
ALTER FUNCTION  bds.fn_session_free_spots(BIGINT)       SET search_path = bds, pg_catalog;
ALTER FUNCTION  bds.trg_fn_booking_capacity()           SET search_path = bds, pg_catalog;
ALTER PROCEDURE bds.sp_book_class(BIGINT, BIGINT)       SET search_path = bds, pg_catalog;

-- unqualified names resolve to bds for every new session of this database
ALTER DATABASE fitness_centre SET search_path = bds, public;
SET search_path = bds, public;

-- verification: nothing of the application is left in public
SELECT n.nspname AS schema_name,
       COUNT(*) FILTER (WHERE c.relkind = 'r') AS tables,
       COUNT(*) FILTER (WHERE c.relkind = 'v') AS views,
       COUNT(*) FILTER (WHERE c.relkind = 'm') AS materialized_views,
       COUNT(*) FILTER (WHERE c.relkind = 'S') AS sequences
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('public', 'bds')
GROUP BY n.nspname;

SELECT COUNT(*) AS members_in_bds FROM bds.member;

-- 24b Nobody except the owner may create objects in public
--     (default since PostgreSQL 15, stated explicitly for older clusters)
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
-- ... and nobody may connect to the database unless explicitly allowed (REQ 25c)
REVOKE ALL ON DATABASE fitness_centre FROM PUBLIC;

-- =====================================================================
-- REQ 25  Roles bds-app (application) and bds-script (reporting script)
-- =====================================================================
-- Neither role is a superuser, owns any table, or is a member of another role
-- (NOINHERIT additionally prevents inheriting privileges of roles granted later).
CREATE ROLE "bds-app"    WITH LOGIN PASSWORD 'ChangeMe-App-2026!'    NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT;
CREATE ROLE "bds-script" WITH LOGIN PASSWORD 'ChangeMe-Script-2026!' NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT;

GRANT USAGE ON SCHEMA bds    TO "bds-app", "bds-script";
GRANT USAGE ON SCHEMA public TO "bds-app", "bds-script";     -- extension functions (unaccent, pgcrypto)

-- 25a (1) write privileges on all tables of bds
GRANT INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA bds TO "bds-app";
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA bds TO "bds-app";
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA bds TO "bds-app";

-- the overview view is read-only for the application
REVOKE INSERT, UPDATE, DELETE ON bds.v_member_overview FROM "bds-app";

-- 25a (2) read privileges
--   * table-level SELECT on every table/view WITHOUT sensitive columns
--   * bds.employee contains salary and the bank account -> NO table-level
--     SELECT, only column-level SELECT on an explicit list of permitted columns
DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN
        SELECT c.relname
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'bds'
          AND c.relkind IN ('r', 'p', 'v', 'm')
          AND c.relname NOT IN ('employee')          -- tables with restricted columns
    LOOP
        EXECUTE format('GRANT SELECT ON bds.%I TO "bds-app"', r.relname);
    END LOOP;
END $$;

GRANT SELECT (employee_id, person_id, branch_id, position_id,
              hire_date, termination_date, is_active)
   ON bds.employee TO "bds-app";

-- 25a (3) make sure no broader read access remains:
--   * a table-level SELECT on employee would cover ALL columns -> remove it
--     (a column-level REVOKE SELECT (salary) would NOT help, see documentation)
REVOKE SELECT ON bds.employee FROM "bds-app";
GRANT SELECT (employee_id, person_id, branch_id, position_id,
              hire_date, termination_date, is_active)
   ON bds.employee TO "bds-app";                   -- re-grant the permitted columns
--   * PUBLIC: every role is implicitly a member of PUBLIC
REVOKE ALL ON ALL TABLES IN SCHEMA bds FROM PUBLIC;
--   * role membership: bds-app must not be a member of any role
DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN
        SELECT g.rolname
        FROM pg_auth_members m
        JOIN pg_roles g ON g.oid = m.roleid
        WHERE m.member = 'bds-app'::regrole
    LOOP
        EXECUTE format('REVOKE %I FROM "bds-app"', r.rolname);
    END LOOP;
END $$;

-- tables created later by postgres in bds: write privileges automatically,
-- read privileges are granted explicitly table by table (as above), so a new
-- table with sensitive columns is never readable by accident
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA bds
    GRANT INSERT, UPDATE, DELETE ON TABLES TO "bds-app";
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA bds
    GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO "bds-app";

-- 25b full privileges on all sequences (identity columns use them)
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA bds TO "bds-app";

-- 25c connection permissions (together with pg_hba.conf, REQ 28)
GRANT CONNECT ON DATABASE fitness_centre TO "bds-app";
ALTER ROLE "bds-app" CONNECTION LIMIT 100;                 -- pool size of the application server
ALTER ROLE "bds-app" SET search_path = bds, public;
ALTER ROLE "bds-app" SET statement_timeout = '30s';        -- runaway queries are cancelled
ALTER ROLE "bds-app" SET idle_in_transaction_session_timeout = '60s';

-- 25d bds-script: read-only access to selected tables (nightly attendance report)
GRANT CONNECT ON DATABASE fitness_centre TO "bds-script";
ALTER ROLE "bds-script" CONNECTION LIMIT 2;
ALTER ROLE "bds-script" SET search_path = bds, public;
ALTER ROLE "bds-script" SET default_transaction_read_only = on;
GRANT SELECT ON bds.branch, bds.room, bds.class_type, bds.class_session,
                bds.booking, bds.check_in, bds.mv_class_attendance_stats
   TO "bds-script";

-- ---------------------------------------------------------------------
-- verification
-- ---------------------------------------------------------------------
-- (1) bds-app is a plain login role: no superuser, no BYPASSRLS, owns no
--     table and is a member of no other role
SELECT r.rolname, r.rolsuper, r.rolinherit, r.rolbypassrls,
       (SELECT COUNT(*) FROM pg_auth_members m WHERE m.member = r.oid)          AS member_of_roles,
       (SELECT COUNT(*) FROM pg_tables t WHERE t.tableowner = r.rolname)         AS owned_tables,
       (SELECT tableowner FROM pg_tables WHERE schemaname = 'bds' AND tablename = 'employee') AS employee_owner
FROM pg_roles r
WHERE r.rolname IN ('bds-app', 'bds-script');

-- (2) table-level privileges of both roles (employee has no SELECT for bds-app)
SELECT grantee, table_name, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS privileges
FROM information_schema.role_table_grants
WHERE grantee IN ('bds-app', 'bds-script', 'PUBLIC') AND table_schema = 'bds'
GROUP BY grantee, table_name
ORDER BY grantee, table_name;

-- (3) effective read access of bds-app on every column of employee
--     (has_column_privilege also takes table-level grants, PUBLIC and role
--      membership into account)
SELECT a.attname AS column_name,
       has_column_privilege('bds-app', 'bds.employee', a.attname, 'SELECT') AS bds_app_can_read
FROM pg_attribute a
WHERE a.attrelid = 'bds.employee'::regclass
  AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY a.attnum;

SELECT has_table_privilege('bds-app', 'bds.employee', 'SELECT') AS table_level_select_on_employee;

-- (4) demonstration as bds-app (SET ROLE switches current_user; every privilege
--     check below is made for bds-app, not for the superuser session)
SET ROLE "bds-app";
SELECT current_user, (SELECT rolsuper FROM pg_roles WHERE rolname = current_user) AS is_superuser;

-- permitted columns can be read
SELECT employee_id, branch_id, position_id, hire_date, is_active
FROM bds.employee
ORDER BY employee_id
LIMIT 5;

-- restricted columns are denied
DO $$
BEGIN
    PERFORM salary FROM bds.employee LIMIT 1;
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'bds-app SELECT salary: %', SQLERRM;
END $$;

DO $$
BEGIN
    PERFORM * FROM bds.employee LIMIT 1;              -- SELECT * includes salary
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'bds-app SELECT *: %', SQLERRM;
END $$;

DO $$
BEGIN
    PERFORM employee_id FROM bds.employee WHERE salary > 50000;   -- also in WHERE
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'bds-app WHERE salary: %', SQLERRM;
END $$;

-- tables without sensitive columns are readable at table level
SELECT COUNT(*) AS members_visible_to_app FROM bds.member;
RESET ROLE;

-- (5) the same from a real bds-app login (psql / pgAdmin connected as bds-app):
--   docker exec -it bds-postgres psql -U bds-app -d fitness_centre
--   fitness_centre=> SELECT salary FROM employee;
--   ERROR:  permission denied for table employee

-- test: bds-script is read-only
SET ROLE "bds-script";
SELECT COUNT(*) AS sessions_visible_to_script FROM bds.class_session;
DO $$
BEGIN
    DELETE FROM bds.check_in WHERE check_in_id = 1;
EXCEPTION WHEN insufficient_privilege OR read_only_sql_transaction THEN
    RAISE NOTICE 'bds-script: %', SQLERRM;
END $$;
RESET ROLE;

-- =====================================================================
-- REQ 26  Column encryption with pgcrypto
--         employee.bank_account_number (IBAN) is encrypted with a symmetric
--         key (AES-256 via OpenPGP). The key is not stored in the database;
--         the HR application passes it per session (here: custom setting).
-- =====================================================================
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;

-- demo key - in production it comes from a secret store / environment variable
SET bds.encryption_key = 'FitHub-HR-Demo-Key-2026-change-me';

ALTER TABLE bds.employee ADD COLUMN bank_account_encrypted BYTEA;

UPDATE bds.employee
SET bank_account_encrypted = pgp_sym_encrypt(bank_account_number,
                                             current_setting('bds.encryption_key'),
                                             'cipher-algo=aes256')
WHERE bank_account_number IS NOT NULL;

-- the plain-text column is removed completely
ALTER TABLE bds.employee DROP COLUMN bank_account_number;

-- what is stored on disk / in backups (unreadable)
SELECT employee_id, encode(substring(bank_account_encrypted FROM 1 FOR 24), 'hex') || '...' AS stored_value
FROM bds.employee
ORDER BY employee_id
LIMIT 3;

-- decryption with the key (HR report)
SELECT e.employee_id,
       p.first_name,
       p.last_name,
       pgp_sym_decrypt(e.bank_account_encrypted, current_setting('bds.encryption_key')) AS bank_account_number
FROM bds.employee e
JOIN bds.person p ON p.person_id = e.person_id
ORDER BY e.employee_id;

-- passwords are not encrypted but hashed (one-way, bcrypt via crypt()):
-- sign-in check of user "tseda" with the demo password
SELECT username,
       password_hash = crypt('FitHub2026!', password_hash)  AS correct_password,
       password_hash = crypt('wrong-password', password_hash) AS wrong_password
FROM bds.user_account
WHERE username = 'tseda';

RESET bds.encryption_key;

-- =====================================================================
-- REQ 27  Row Level Security
--         A member signed in to the portal sees only his/her own bookings.
--         The application sets the member id after sign-in:
--             SET bds.current_member_id = '<id>';
--         Reporting (bds-script) may read everything; the table owner
--         (postgres, superuser) bypasses RLS.
-- =====================================================================
ALTER TABLE bds.booking ENABLE ROW LEVEL SECURITY;

CREATE POLICY booking_own_rows ON bds.booking
    FOR ALL
    TO "bds-app"
    USING      (member_id = NULLIF(current_setting('bds.current_member_id', TRUE), '')::BIGINT)
    WITH CHECK (member_id = NULLIF(current_setting('bds.current_member_id', TRUE), '')::BIGINT);

CREATE POLICY booking_reporting_read ON bds.booking
    FOR SELECT
    TO "bds-script"
    USING (TRUE);

-- demonstration
SELECT COUNT(*) AS all_bookings_as_postgres FROM bds.booking;

SET ROLE "bds-app";
SET bds.current_member_id = '3';
SELECT booking_id, member_id, session_id, status FROM bds.booking ORDER BY booking_id;   -- only member 3

-- inserting a booking for somebody else violates WITH CHECK
DO $$
BEGIN
    INSERT INTO bds.booking (member_id, session_id, status) VALUES (4, 61, 'booked');
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'RLS: %', SQLERRM;
END $$;

RESET bds.current_member_id;
SELECT COUNT(*) AS bookings_without_member_context FROM bds.booking;  -- 0 rows
RESET ROLE;

SET ROLE "bds-script";
SELECT COUNT(*) AS bookings_visible_to_reporting FROM bds.booking;    -- all rows
RESET ROLE;

-- =====================================================================
-- REQ 28  Network access - see config/pg_hba.conf and the documentation.
--         After editing pg_hba.conf the rules are reloaded and checked:
-- =====================================================================
-- SELECT pg_reload_conf();
-- SELECT line_number, type, database, user_name, address, netmask, auth_method, error
-- FROM pg_hba_file_rules ORDER BY line_number;

-- =====================================================================
-- REQ 29a-1  pgAudit - installation and server configuration (step 1 of 2)
--
--   pgAudit is not part of core PostgreSQL. The Docker image of this project
--   installs the package postgresql-17-pgaudit (docker/postgres/Dockerfile);
--   on a Debian/Ubuntu server:  sudo apt install postgresql-17-pgaudit
--   The library must be loaded when the server starts -> shared_preload_libraries
--   + RESTART. Without the restart CREATE EXTENSION pgaudit fails.
-- =====================================================================
-- the package is installed (otherwise stop here - a server with an unknown
-- library in shared_preload_libraries would not start)
SELECT name, default_version, installed_version
FROM pg_available_extensions
WHERE name = 'pgaudit';

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_available_extensions WHERE name = 'pgaudit') THEN
        RAISE EXCEPTION 'pgaudit is not installed - rebuild the image: docker compose up -d --build';
    END IF;
END $$;

SHOW shared_preload_libraries;          -- empty in the Docker image; append, never overwrite other libraries

-- [run separately - ALTER SYSTEM is not allowed in a transaction block]
ALTER SYSTEM SET shared_preload_libraries = 'pgaudit';

SELECT pg_reload_conf();                -- re-reads the configuration; preload libraries need a restart

SELECT name, setting, pending_restart
FROM pg_settings
WHERE name = 'shared_preload_libraries';  -- pending_restart = true: the change waits for a restart

-- =====================================================================
--  >>> RESTART THE SERVER NOW <<<
--      Docker :  docker compose restart postgres
--      Linux  :  sudo systemctl restart postgresql
--  then continue with part2_security_after_restart.sql
-- =====================================================================
