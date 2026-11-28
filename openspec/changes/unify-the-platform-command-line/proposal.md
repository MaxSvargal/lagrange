## Why

A read-only audit of the platform command line on 2026-11-13 found that the
same kind of command behaves differently depending on who wrote it. Each item
below was checked against the tree before it was written here.

- `mix lagrange.loop inbox` is slow and writes. It calls
  `Watch.view(root, HEAD, [])` (`lagrange.loop.ex:819`), whose `view/3`
  runs `checkout --force` and `clean -fdx` on the watch worktree
  (`watch.ex:467-468`) and gets no host profile (`watch.ex:965-967`), then
  withdraws asks and writes events (`lagrange.loop.ex:822`). It took more
  than 120 s on the server on 2026-11-12. `status` also writes through
  `Inbox.withdraw` (`lagrange.loop.ex:1547`).
- `Mix.Task.run("app.config")` runs for every subcommand
  (`lagrange.loop.ex:94`), and one `@switches` list serves all 24
  subcommands (`lagrange.loop.ex:68-89`).
- Four tasks drop an unknown flag silently: `host.status.ex:22`,
  `host.rollback.ex:24`, `host.run.ex:22`, `gatehouse.step.ex:25`. A typo
  `--hots X` rolls back the default host.
- `--by` is validated by `gatehouse.openspec.approve` (`:68-72`) and
  turned into `person` for any typo by `lagrange.loop.ex:319` and `:407`.
- `lagrange.loop approve` always commits (`lagrange.loop.ex:134-136`),
  `gatehouse.openspec.approve` does not unless `--commit`; `priority`
  commits (`priority.ex:43`) and says so nowhere.
- `--dry-run` means "run nothing" in `host.pg_upgrade` and "run ansible
  `--check --diff` on the host" in `host.converge` (`:79-88`).
- `lagrange-prepush` (`loop_host/files/lagrange-prepush`) mishandles a
  second start of a running sha: line 110 skips it, line 155 deletes its log
  and exit file, line 159 fails on the existing unit; its own errors exit 2,
  as `mix` does.
- A product alias shadows the platform: RESHER `mix.exs:212` defines
  `openspec.check`, `tools/mix/tasks/openspec.ash.sync.ex` duplicates
  `gatehouse.openspec.ash_sync`, and the alias gate lists
  (`mix.exs:213-262`) drift from `gates:` in `.gatehouse.exs`, so `mix
  precommit` differs from `mix gatehouse.run precommit`.
- About 20 tasks are one check each, three tasks do `passed`, three print an
  inbox and three a metrics report.

## What Changes

One convention for names, flags, output and exit codes
(`verification/FR-1196` to `1199`, the table is in `design.md`), then the
fixes ranked by the pain they cause an operator.

1. **Inbox reads** (`coding-loop/FR-335`): git show/archive, the profile,
   withdrawal in the watch tick.
2. **Status reads** (`coding-loop/FR-336`).
3. **Startup and flags per subcommand** (`coding-loop/FR-337`).
4. **Unknown flags refused** (`deployment/FR-353`, `verification/FR-1199`).
5. **`--by` strict** (`coding-loop/FR-338`, `verification/FR-1198`).
6. **One default for approve, announced commits** (`coding-loop/FR-339`).
7. **`--dry-run` means one thing** (`verification/FR-1197`,
   `deployment/FR-353`).
8. **`lagrange-prepush` idempotent, own exit codes, `--list`, lookup by
   branch** (`deployment/FR-354`).
9. **Shadow check** (`verification/FR-1202`). The recording of a pass from a
   product alias stays in the draft
   `record-a-pass-from-a-products-own-prepush` (`testing/FR-1226` to
   `1228`); this change does not repeat it and links it.
10. **Simplify**: `pause|resume` target grammar (`coding-loop/FR-340`), one
    inbox, one metrics report, one roadmap (`verification/FR-1201`), single
    checks as `gatehouse.step NAME` and one `passed` task
    (`verification/FR-1200`), removal of dead shims and one-off migrators
    after a caller search (`verification/FR-1203`).

Every rename leaves the old name as a shim that prints the new one for one
release (`design.md`, migration plan). Nothing is removed before
`cli_names --callers` finds no caller.

**Boundary with `pack-the-operator-steps-into-tasks`.** That draft adds new
commands (wrapper, `run --detach`, `inbox --full`, `commit_readonly`,
`worktree`, `land`). This change changes existing ones. The single overlap,
`inbox`, is split: `--full` and its wall-time record stay there; making
`inbox` read-only and fast is here (`coding-loop/FR-335`), and the pack
change's `--full` task depends on it. The gaps found by the audit that add
commands (`lagrange.loop stop LOOP`, `answer` resuming the run, a list of
every hold with the command that lifts it, the mirror's post-receive forward
log) were added to that draft.

## Impact

Apps: `lagrange_loop`, `lagrange_host`, `gatehouse`, `gatehouse_openspec`,
and the `lagrange_gen`, `lagrange_billing` and `lagrange_storage` task
names. Capabilities: `verification`, `coding-loop`, `deployment`. Related
drafts: `pack-the-operator-steps-into-tasks` (new commands, linked both
ways), `record-a-pass-from-a-products-own-prepush` (alias recording).

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host`: the prepush script
  changes exit codes (2 to 64-69).
  Cost: callers that test for 2 change.
  Escape hatch: none needed; no caller is known, to be confirmed by the
  caller search in task 1.8.

- The orchestrator and every lane agent: scripts and prompts that type
  `--staging`, `--hots`-style flags or old task names.
  Cost: one release of shim output on stderr.
  Escape hatch: the old name works for one release.
- Products (RESHER, Reelsberry, Axonn): `mix.exs` aliases and docs that call
  renamed tasks.
  Cost: a rename in each product; the shadow check lists them.
  Escape hatch: the shim, and the check warns instead of failing.
