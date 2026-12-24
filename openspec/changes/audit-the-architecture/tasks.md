## 1. Operator decisions

- [x] 1.1 Decide the rotation model of D7 finding 1: a key ring where the previous key still verifies and decrypts until a re-encryption ends, or accept that a rotation signs everyone out; and whether `Lagrange.Resource.Secrets.Encrypted` becomes the one at-rest type. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: A key ring. The previous key still verifies and decrypts until the re-encryption ends, so a rotation signs no one out and no operator re-enrolls. `Lagrange.Resource.Secrets.Encrypted` becomes the one at-rest type, and the other two mechanisms and their re-encryptors go (rule 8).
- [x] 1.2 Decide the tenant-database target per cluster (S7): today's ceiling of 85, or a larger one with a bigger `max_connections` and prepared statements handled under transaction pooling. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: Target 500 tenant databases per cluster. How (pool size, `max_connections`, prepared statements under transaction pooling, or more clusters) is chosen in 4.5 from the 2.2 measurement.
- [x] 1.3 Decide the longest a job may wait after its node is lost, per queue (S3), starting with `identity_mail`. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: Ten minutes, for every queue, starting with `identity_mail`. Work longer than that is split into stages, as the engine's stages already are.
- [x] 1.4 Decide whether restoring one tenant's platform data is a product promise (S9), and whether the export may carry its sensitive attributes encrypted for that tenant. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: Yes, restoring one tenant's platform data is a product promise. The export carries sensitive attributes encrypted for that tenant, and gets an import.
- [x] 1.5 Decide where the one HTTP client lives so payments, storage, ai and model_access use it (S8), given that payments is in the `library` layer and cannot depend on the kernel, and whether it opens a breaker. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: `Lagrange.Http` with `Redact` and `Destination` moves from the kernel into a new `library`-layer package, `lagrange_http`, that payments, storage, ai and model_access all use. It opens a breaker per destination host.
- [x] 1.6 Decide whether the platform runs as a cluster (D3): turn distribution on, or replace the four `:global` locks with database locks. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: No cluster for now. The four `:global` locks become Postgres advisory locks, which hold on one node and on several.
- [x] 1.7 Decide whether reading `AuditLive` leaves an audit entry (D2, `audit_live.ex:5`). Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: Yes. Reading `AuditLive` leaves an audit entry.
- [x] 1.8 Decide how far a bad release can be rolled back (S5). Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: Any of the last several releases is restorable. A contraction that cannot run `down` ships in its own release, after the expansion it follows has served, so a rollback never crosses it.
- [x] 1.9 Decide whether the platform's failure scenarios are drilled (S2, S3, S6, S8, S9). Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: Yes. Recurring drills on a staging host: a node killed, a provider that stops answering, one tenant restored, a key rotated. Each drill is the check of its follow-up change.

## 2. Checks of this audit

- [ ] 2.1 Read the deployed values of the Oban plugins, the platform supervisor's intensity and the pool sizes on the production host, read-only. Verify each S2, S3 and S7 verdict still holds or is corrected here. {no-behavior: a measurement} {tier: standard}
- [ ] 2.2 Read the pgbouncer version on the tenant cluster and run one tenant app query through it with named prepared statements. Verify the S7 inference is confirmed or removed. {no-behavior: a measurement}
- [ ] 2.3 Recount the module cycles of D5 with each Ash domain and its resources merged into one node. Verify the engine's remaining component is named by module. {no-behavior: a measurement} {tier: standard}
- [ ] 2.4 Check ADR 0001 against `StageRunner`, and ADRs 0004, 0012 and 0013 against the tree. Verify each row of D4 has a status other than "not checked". {no-behavior: a measurement} {tier: standard}
  - Checked 2026-11-24 at 5c71a6149; D4 corrected. 0001: drift, and wider than D4 said. The decision is reversed and no record supersedes it: the job starts a stage and does not run it (`packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex:2-3`, `await_ms: 0` at `:42`; `workers/stage_worker.ex:14-17`, "a running stage holds no queue slot"), and `agents/FR-397`, which the runner cites, is in no spec. 0004: holds by structure; the module and the test it names are gone, and the engine takes no dependency on model access, so the layer gate refuses a reader. Only prose and a config key keep the old name (`roles/model/guard.ex:230,249`). 0012: holds; `capability: []` and the directions are in `ops/layers.exs`. 0013: holds and unused here; its header still says "proposed" while `platform/FR-255` and `docs/agents/conventions.md` enforce it.
- [ ] 2.5 Record the D5 metrics as `MEASURED` rows in `docs/agents/measurements.md`, each with the command that reproduces it. Verify each row reproduces. {no-behavior: a measurement} {tier: standard}

## 3. Additions to decided follow-ups

- [ ] 3.1 Add to the draft of `keep-the-core-compact` task 4.1: each extension's supervisor has its own restart intensity, does not escalate to `Lagrange.Platform`, and its processes run under `max_heap_size`. Verify the draft names S2. {no-behavior: a decision to draft} {tier: standard}

## 4. Follow-up changes

Each is its own change, drafted from this design.

- [ ] 4.1 Draft `rotate-every-secret-on-a-key-ring` (after 1.1). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 4.2 Draft `scope-every-topic-to-a-tenant` and `cap-the-unauthorized-calls`. Verify the drafts pass `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 4.3 Draft `rescue-a-lost-job-in-minutes` (after 1.3). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.4 Draft `restore-one-tenant` (after 1.4). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 4.5 Draft `size-the-tenant-database-cluster` (after 1.2 and 2.2). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 4.6 Draft `fail-fast-on-an-outside-outage` (after 1.5). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.7 Draft `lock-through-the-database` (after 1.6). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.8 Draft `break-the-engine-cycle` (after 2.3). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.9 Draft `split-the-loop-runner` and `split-the-gate-runner` along the seams of D6. Verify the drafts pass `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.10 Draft `keep-hot-paths-off-persistent-term`. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.11 Draft `audit-the-audit-reader` (after 1.7). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.12 Draft `roll-back-any-recent-release` (after 1.8). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.13 Draft `drill-the-failure-scenarios` (after 1.9), one drill per scenario of D1 whose verdict is not "holds". Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}

## 5. Gates

- [ ] 5.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs} {tier: standard}
