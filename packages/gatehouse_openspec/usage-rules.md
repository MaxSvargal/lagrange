# Gatehouse.OpenSpec usage rules

- `mix igniter.install gatehouse_openspec` sets this up in a project with an
  `openspec/` tree, and does nothing without one.
- The package is a Claude Code plugin; the root `.claude-plugin/marketplace.json`
  lists it. Run the coding loop with `mix lagrange.loop`.
- List `Gatehouse.OpenSpec` under `extensions:` in `.gatehouse.exs`; its
  paths come from `openspec:`.
- Take a new requirement id from `mix gatehouse.openspec.id_next`; never
  reuse a gap. It skips every number the source cites.
- `mix gatehouse.handback` calls `Gatehouse.OpenSpec.Renumber.run/3` on
  its trial merge: a lane's `draft` change id the base has since taken
  moves to the next free id in one commit; an approved change's id fails
  the hand-back instead.
- Cite only an id a spec holds; `cited:` holds the per-namespace count of
  those no spec holds, and it only falls.
- A change's `status:` is one of the configured vocabulary; `draft` with a
  ticked task is `in-progress`.
- At archive, each contract test becomes a row of `<root>/promoted.tsv`
  (`change<TAB>test<TAB>live`) naming the live test that grades its
  behaviour, and the change's `contract/` directory is deleted.
  `mix gatehouse.openspec.archive` does both, and refuses a contract test no
  live test grades: copy it into the suite with its scenario ids first.
- Key a test by its scenario id (`@tag scenario: "<cap>/FR-<n>/S<k>"`) or give
  the scenario a row in the `unlinked:` baseline.
- Ask `Gatehouse.OpenSpec.Roadmap.planned?/3` and
  `Gatehouse.OpenSpec.Roadmap.maintenance?/3` whether a draft is planned or
  a maintenance draft; never restate the rule.
- Grade a change with `mix gatehouse.openspec.ash_verify <change>`; take its
  `.baseline.json` with `--snapshot` when the change starts. A product's
  Ash domains, default app and `requires:` probes go under
  `openspec: [ash_verify: [...]]`, never in a copy of the task.
- `AshVerify.default_capabilities/0` lists the probes every product has;
  `AshVerify.domains/1` the domains a product's settings grade; and
  `AshVerify.evaluate/5` grades a contract against facts handed to it,
  running nothing.
- A product's solo task (`ash_verify: [solo_task:]`) starts what its
  children share, calls `Solo.run/3` with their environment, and stops
  it; `Solo.parse/1` and `Solo.children/3` are the protocol it runs.
- `mix gatehouse.sessions ingest [--dir DIR]` reads the harness transcripts
  whose working directory is a worktree of this checkout into
  `agent_usage`, `agent_reliability` and person `wait` events
  (`Gatehouse.OpenSpec.Sessions.ingest/2`), priced
  from `prices:` and `prices_as_of:` in `.gatehouse.exs`. Run it again
  freely: an agent adds only its new messages.
- `Gatehouse.OpenSpec.Metrics.week/2` computes a window's figures from
  decoded events, the history `Metrics.History.read/3` returns and the
  change metadata `Metrics.History.changes/1` returns; it reads no file,
  so a caller builds the inputs once and computes several weeks.
- Commit a task with `mix gatehouse.openspec.task_commit CHANGE TASK`; a
  runner that commits for its coder builds the message with
  `Gatehouse.OpenSpec.TaskCommit.message/3`, never by hand.
