-- migration-version: 20261015164305
BEGIN;

INSERT INTO hosting_projects (id, owner_ref, name)
VALUES ('01890000-0000-7000-8000-000000000003', '01890000-0000-7000-8000-0000000000a1', 'fixture');

INSERT INTO engine_threads (id, tenant_id, project_id)
VALUES ('01890000-0000-7000-8000-000000000004', '01890000-0000-7000-8000-0000000000a1', '01890000-0000-7000-8000-000000000003');

INSERT INTO engine_runs (id, tenant_id, thread_id, instruction, starting_stage, route, route_decided_by, route_reason, pipeline, state)
VALUES ('01890000-0000-7000-8000-000000000001', '01890000-0000-7000-8000-0000000000a1', '01890000-0000-7000-8000-000000000004', 'fixture run', 'briefer', 'build', 'rule', 'backfill', 'build', 'completed');

INSERT INTO engine_stages (id, run_id, tenant_id, role, input_tokens, output_tokens, turns, account_sessions, output)
VALUES ('01890000-0000-7000-8000-000000000002', '01890000-0000-7000-8000-000000000001', '01890000-0000-7000-8000-0000000000a1', 'briefer', 10, 20, 1, '{}', '{"note": "fixture"}');

COMMIT;
