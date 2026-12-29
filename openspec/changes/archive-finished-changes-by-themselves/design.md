## Context

Lane report `/home/gate/manual/lanes-1218/rsarch-1219.report` traced a
product's unarchived changes to three platform causes; the proposal names
them.

## Decisions

- **D1. `scenario` is the one key.** `LagrangeTestKit.ScenarioReport`
  defaults to `[:scenario]`, the verification specs and the platform's own
  tests key by it; only `docs/agents/conventions.md` said `criterion`. The
  docs change, not the default, and each of `scenario_tags:` and
  `key_tags:` defaults from the other so a product renames its tag in one
  place.
- **D2. A key-only test diff is read from the diff.** Every changed line of
  the file must be an added blank line or an added `@tag`, `@moduletag` or
  `@describetag` line whose key is one of the project's key or scenario
  tags and whose value is a string or a list of strings. A removed line, a
  bare-atom tag (`@tag :skip`) or another key keeps the finding.
- **D3. An archive-only red is agent work.** `after archive:` reasons are
  scenario-link and obligation-lock findings of the archived tree: keying a
  test or writing one fixes them. They go through the finish's existing
  repair (`finish_repairs:`); any other reason (an undecided SCR) still
  parks with a person item.
- **D4. The archive refuses an ungraded contract test and copies none.** Only
  the change's author knows which package's suite takes a test, and a test
  written before its code often needs an edit to compile there. The refusal
  names the test and its scenarios. The loop archives through the same call,
  so it gets the reason as an `after archive:` one and repairs it (D3).
- **D5. A replay promotes nothing.** `Gatehouse.OpenSpec.ArchiveMove` replays an
  archive over a tree that holds only `openspec/`, so it passes `promote: false`.

## Forward review

### Related changes

- `let-an-agent-rewrite-a-test-under-review` (`verification/FR-1044`, approved): also modifies `verification/FR-1002`; whichever archives second rebases its delta.
- `read-a-products-openspec-dialect` (`verification/FR-999`, in progress): its named-tag setting is the `key_tags:` this change defaults.
- `check-the-archived-tree-before-an-archive` (`verification/FR-1073`): gives the `after archive:` reasons this change repairs.

### Options

Two-way door: each part reverts alone; a product that set `key_tags:` keeps its setting.

### Load and time budget

One extra `git diff` of a test file the rule would refuse; one repair turn per finished change with an archive-only red, bounded by `finish_repairs:`.

### Complexity

One default in `Gatehouse.Tests.Settings`, one clause in `Gatehouse.SourceRules.TestIntegrity`, one branch in `Lagrange.Loop.Runner`.

### Resource bounds

The diff read is one file's; the repair is bounded by `finish_repairs:`.

### Recursion and re-entry

After a repair the archive check runs again; past `finish_repairs:` the change parks.

### Failure and degraded mode

A diff that cannot be read keeps the finding; a repair that fails parks the change as before.

### Security and tenancy

None: a key tag changes no assertion; skip tags and removed lines still block.

### Public interface

`tests: [scenario_tags:]` now also sets the key tags when `key_tags:` is unset, and the reverse.

### Observability

The repair is a `finish_repair` event of kind `archive_ready`; the park after it names the reasons.

### Second and third step

Key the platform's own 74 `@tag criterion:` tests by `@tag scenario:`.
