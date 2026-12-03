-- SDF Reporting: group roles and grants. Run after 001-reporting-schema.sql, as a superuser or
-- a role with CREATEROLE. Status: proposal. Safe to run twice.
--
-- These are group roles (NOLOGIN, no passwords). Create one LOGIN per program in each environment
-- and grant it ONE group, with the password kept in that environment's secret store, e.g.:
--   CREATE ROLE reporting_worker_dev LOGIN PASSWORD '...';  GRANT reporting_writer TO reporting_worker_dev;
--
--   reporting_owner  : the migration job; owns the schema and tables
--   reporting_writer : the Reporting worker; reads and writes report tables, cannot change their shape
--   reporting_reader : the Reporting API; SELECT only

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'reporting_owner')  THEN CREATE ROLE reporting_owner  NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'reporting_writer') THEN CREATE ROLE reporting_writer NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'reporting_reader') THEN CREATE ROLE reporting_reader NOLOGIN; END IF;
END
$$;

-- The migration owner owns everything in the schema.
ALTER SCHEMA reporting OWNER TO reporting_owner;
DO $$
DECLARE t record;
BEGIN
    FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'reporting' LOOP
        EXECUTE format('ALTER TABLE reporting.%I OWNER TO reporting_owner', t.tablename);
    END LOOP;
END
$$;

REVOKE ALL ON SCHEMA reporting FROM PUBLIC;
GRANT USAGE ON SCHEMA reporting TO reporting_writer, reporting_reader;

-- Worker: read and write rows (no DELETE: corrections are new events, not removed rows).
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA reporting TO reporting_writer;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA reporting TO reporting_writer;

-- API: read only.
GRANT SELECT ON ALL TABLES IN SCHEMA reporting TO reporting_reader;

-- Tables the migration owner creates later get the same grants.
ALTER DEFAULT PRIVILEGES FOR ROLE reporting_owner IN SCHEMA reporting
    GRANT SELECT, INSERT, UPDATE ON TABLES TO reporting_writer;
ALTER DEFAULT PRIVILEGES FOR ROLE reporting_owner IN SCHEMA reporting
    GRANT USAGE ON SEQUENCES TO reporting_writer;
ALTER DEFAULT PRIVILEGES FOR ROLE reporting_owner IN SCHEMA reporting
    GRANT SELECT ON TABLES TO reporting_reader;
