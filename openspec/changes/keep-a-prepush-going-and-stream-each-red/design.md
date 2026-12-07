## Context

A gate stops at its first red in three places: the test lanes of one step (`testing/FR-1073`, `Gatehouse.Tests.Lanes`), the prepush cheap stage and fast reds (`testing/FR-1308`, `testing/FR-1321`, `Gatehouse.Gates.Cheap`), and the server proof's unit environment (`deployment/FR-257`). The owner's decision of 2026-12-04 makes keeping going the default and asks that each red reach the agent at once.

## Evidence

- `packages/gatehouse/lib/gatehouse/tests/lanes.ex:640` read `keep_going? = Keyword.get(opts, :keep_going, System.get_env("GATEHOUSE_KEEP_GOING") == "1")`: unset stopped.
- `packages/gatehouse/lib/gatehouse/gates/cheap.ex:35` read `def stops?(opts), do: opts[:all] != true and env(@stop_env) != "0"`: the cheap stop held whatever `GATEHOUSE_KEEP_GOING` said.
- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:196` read `lagrange_loop_keep_going: 0`, and `files/lagrange-prepush:544` fell back to 0.
- `packages/gatehouse/lib/gatehouse/gates.ex` `red_first/4` already prints `red: STEP failed after Ns; ...` as a step fails (`testing/FR-1238`), so a red's moment is known there; nothing wrote it where an agent could read it apart from the whole log.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix-seat` sends back the work tree as `git add -A` sees it, so an ignored file does not come back.
- `.gatehouse/skills.json` is a tracked file of a product (`packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex:21`), so `.gatehouse/` cannot be ignored whole.

## Goals / Non-Goals

Goals: keep going by default with one switch to stop; each red on stderr and in a file the moment it lands; the file back through the shim; the skill telling an agent to work the reds while the run goes on. Non-goals: see proposal.md.

## Decisions

- **D1. One switch, `GATEHOUSE_KEEP_GOING`, read in one place.** `Gatehouse.Reds.keep_going?/1` is true unless the value is `"0"`. The lane runner and `Gatehouse.Gates.Cheap.stops?/1` both read it; `--stop-at-first-red` of `mix gatehouse.run` sets `GATEHOUSE_KEEP_GOING=0` for its run through the scoped `:env` override of `Gatehouse.Config.env/1`, which every process the run starts reads; a suite gets 0 anyway (D2). `GATEHOUSE_CHEAP_STOP=0` and `--all` still turn the cheap stop off under 0.
- **D2. A suite's fixture runs stop at their first red.** The lane runner hands each suite `GATEHOUSE_KEEP_GOING=0` (it handed it unset), so tests written against the old default keep their meaning whatever the outer run says; a test that wants the default sets its own environment.
- **D3. The red is recorded in `red_first/4`.** It already runs once per failed result as the result lands, in the early cheap stage and in the main run. `Gatehouse.Reds.record/2` prints the line through `Mix.shell().error/1` and appends the row; `Gates.main/3` empties the file first. A failure to write the file never fails the run.
- **D4. Git never sees the record.** `reset/1` writes `.gatehouse/.gitignore` with `/reds.jsonl` and `/.gitignore` only where none is, so a product's tracked `.gatehouse/` files are untouched. The seat force-adds those two files to the tree it sends back; the shim removes the local untracked copies the patch adds, so a second run's record applies over the first.
- **D5. The server proof follows the default.** `lagrange_loop_keep_going` defaults to 1 and the helper falls back to 1; settings of 0 stop it, and `--keep-going` and `--nightly` override them.

## Risks / Trade-offs

- [A red run now takes as long as a green one] -> the agent works each red as it lands; `--stop-at-first-red` gives the old one-red pass when the task wants it.
- [A test that relied on the unset default stopping] -> D2 keeps suites on the old default; the tests that run `Lanes` or `Gates` in process set `keep_going: false` or `GATEHOUSE_KEEP_GOING=0` themselves.
- [`testing/FR-1308/S3` and the server-proof scenarios of `bound-the-prepush-plan-and-stop-it-at-the-first-red` no longer hold] -> this change's deltas and the superseded marks name them; their archive takes this change's text.
