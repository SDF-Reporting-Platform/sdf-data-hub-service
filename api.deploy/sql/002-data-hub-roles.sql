-- SDF Data Hub: group roles and grants. Run after 001-data-hub-schema.sql, as a superuser or
-- a role with CREATEROLE. Status: proposal. Safe to run twice.
--
-- These are group roles (NOLOGIN, no passwords). Create one LOGIN per program in each environment
-- and grant it ONE group, with the password kept in that environment's secret store, e.g.:
--   CREATE ROLE data_hub_worker_dev LOGIN PASSWORD '...';  GRANT data_hub_writer TO data_hub_worker_dev;
--
--   data_hub_owner  : the migration job; owns the schema and tables
--   data_hub_writer : the Data Hub worker; reads and writes report tables, cannot change their shape
--   data_hub_reader : the Data Hub API; SELECT only

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'data_hub_owner')  THEN CREATE ROLE data_hub_owner  NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'data_hub_writer') THEN CREATE ROLE data_hub_writer NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'data_hub_reader') THEN CREATE ROLE data_hub_reader NOLOGIN; END IF;
END
$$;

-- The migration owner owns everything in the schema.
ALTER SCHEMA data_hub OWNER TO data_hub_owner;
DO $$
DECLARE t record;
BEGIN
    FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'data_hub' LOOP
        EXECUTE format('ALTER TABLE data_hub.%I OWNER TO data_hub_owner', t.tablename);
    END LOOP;
END
$$;

REVOKE ALL ON SCHEMA data_hub FROM PUBLIC;
GRANT USAGE ON SCHEMA data_hub TO data_hub_writer, data_hub_reader;

-- Worker: read and write rows (no DELETE: corrections are new events, not removed rows).
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA data_hub TO data_hub_writer;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA data_hub TO data_hub_writer;

-- API: read only.
GRANT SELECT ON ALL TABLES IN SCHEMA data_hub TO data_hub_reader;

-- Tables the migration owner creates later get the same grants.
ALTER DEFAULT PRIVILEGES FOR ROLE data_hub_owner IN SCHEMA data_hub
    GRANT SELECT, INSERT, UPDATE ON TABLES TO data_hub_writer;
ALTER DEFAULT PRIVILEGES FOR ROLE data_hub_owner IN SCHEMA data_hub
    GRANT USAGE ON SEQUENCES TO data_hub_writer;
ALTER DEFAULT PRIVILEGES FOR ROLE data_hub_owner IN SCHEMA data_hub
    GRANT SELECT ON TABLES TO data_hub_reader;
