## 1. The hook

- [x] 1.1 Write `verification/FR-1139/S1` to `S7` first over fixture transcripts (a person's message, an `AskUserQuestion` call and result, in the shapes `Gatehouse.OpenSpec.Sessions.Transcript` parses), fixture settings and a temp git common directory; then add `person-gate.sh` (command-position word match, digest, answer lookup after the last text `user` line, ledger row, `allow` or `deny` JSON) and its `PreToolUse` entry for `Bash` in `hooks/hooks.json`; verify S1 to S7 and that `claude_plugin_test.exs` still passes. Oracle: a hook that matches the digest of the command's first word only passes S3's edit; one that ignores the latest `user` line passes S6; one that records the row after the command (never) passes S2.
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse_openspec/test/claude_plugin_person_gate_test.exs,packages/gatehouse_openspec/test/claude_plugin_test.exs`: the gate's tests green; 3 tests of `claude_plugin_test.exs` on skill texts are red on `main` too.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/person-gate.sh -- the digest of the command's first word only
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_test.exs -- "an edited command is refused with its own digest"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/person-gate.sh -- a later text line of the person keeps the answer
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_test.exs -- "a newer message ends the answer"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/person-gate.sh -- the ledger row is never written
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_test.exs -- "a replay is refused"
- [x] 1.2 Write `verification/FR-1140/S1` to `S5` first, then add the main-session check (`agent_id`, `GATEHOUSE_ACTOR`), `openspec: [standing_permissions:]`, the `permission:` authority and the commit trailer check to `person-gate.sh`; verify S1 to S5. Oracle: testing only `agent_id` passes S1 and fails S2; reading a permission from the answer path passes S3 without a ledger row.
  Verify: the file's 18 tests green.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/person-gate.sh -- the `GATEHOUSE_ACTOR` check removed, only `agent_id` tested
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_test.exs -- "a loop actor is refused even with an answer or a permission"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/person-gate.sh -- a permission allows without its ledger row
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_test.exs -- "a standing permission runs with no question and is logged"
- [x] 1.3 Add `openspec: [person_gated:, standing_permissions:]` to the `Gatehouse.OpenSpec` defaults and validation, `mix gatehouse.openspec.gate_export` writing `_build/gatehouse_person_gate.json` with the hash of `.gatehouse.exs`, and `session-start.sh` calling it; the hook rewrites the file when the hash differs; verify with a settings test (unknown key refused, defaults empty) and a hook test over a changed `.gatehouse.exs`. Oracle: an export that skips the hash serves a removed permission after the person deletes it.
  Verify: `lagrange-lane-run lagrange files:` over the gate's, the settings', the session start's and the protected paths' tests.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/person-gate.sh -- the hash of `.gatehouse.exs` is not compared
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_test.exs -- "a changed .gatehouse.exs is exported once and its removed permission is gone"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/person-gate.sh -- a stale export still serves its permissions
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_test.exs -- "a failed export keeps the gate, grants no permission and is not repeated"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- a prepared checkout does not export
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs -- "a checkout with person-gated commands exports them, prepared or not"
- [x] 1.4 Add the gated words to the corpus of `mix gatehouse.hooks.check` (`verification/FR-1052`) so a read-only command quoting them passes every `Bash` hook; verify `rg -n "person_gated" packages/gatehouse_openspec/lib` finds the corpus source and the check's test passes. Oracle: a corpus without the quoted forms misses a hook that refuses `echo "mix lagrange.loop accept"`.
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse_openspec/test/gatehouse/open_spec/hooks_check_test.exs`; `rg -n person_gated packages/gatehouse_openspec/lib` names `hooks_check.ex`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/hooks_check.ex -- the corpus without the quoted person-gated forms
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/hooks_check_test.exs -- "quoting a person-gated command passes and a hook that refuses it is named"

## 2. The scope

- [x] 2.1 Write `verification/FR-1141/S1` to `S4` first over two fixture repositories, a linked worktree and a symlink; then add `path-in-repo.sh` (absolute path through `..` and symlinks, the nearest existing ancestor, git common directory comparison) and call it from `contract-guard.sh`; verify S1 to S4 and the existing `contract-guard.sh` tests. Oracle: comparing the path's top-level with the project's passes S1 and fails S2's worktree; not resolving symlinks passes S4's link. {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse_openspec/test/claude_plugin_path_scope_test.exs,packages/gatehouse_openspec/test/claude_plugin/contract_guard_test.exs`.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/path-in-repo.sh -- the path's top level compared, not the git common directory
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_path_scope_test.exs -- "the product's own denials hold"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/path-in-repo.sh -- symlinks not followed
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_path_scope_test.exs -- "a path cannot hide its repository"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/contract-guard.sh -- the scope's answer ignored
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_path_scope_test.exs -- "a foreign contract is not guarded"
- [x] 2.2 Add a "Path lists and their repository" section to `docs/agents/conventions.md` stating that a product's guard calls `path-in-repo.sh` before matching, with the command; verify `rg -n "path-in-repo" docs/agents/conventions.md` finds it and `mix docs.rules` passes. Oracle: a section without the command leaves the rule unenforced and `docs.rules` counts it.
  Verify: `rg -n "path-in-repo" docs/agents/conventions.md` finds the command; `mix docs.rules` exits 0.

## 3. The orchestrator

- [x] 3.1 Write `coding-loop/FR-195/S1` to `S4` first in the plugin test, then add `references/person-gated.md` (the two ways, the question template with `cmd:`, the digest recipe, the terminal-tab fallback, the ledger and trailer rules) and amend `SKILL.md`'s role table, "Approvals" and "Never" lists to point to it, keeping the file under 300 lines and the push and production rule; verify S1 to S4 and `coding-loop/FR-120/S1` to `S3`. Oracle: a recipe that hashes the command with a trailing newline passes S1 and fails S2.
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse_openspec/test/claude_plugin_person_gate_skill_test.exs,packages/gatehouse_openspec/test/claude_plugin_test.exs`.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/person-gated.md -- the recipe hashes the command with a trailing newline
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_skill_test.exs -- "the printed recipe is the hook's digest"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/person-gated.md -- the terminal tab without the answer as its condition
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_skill_test.exs -- "the fallback needs the per-command answer"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md -- the "Never" list without the exception
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_person_gate_skill_test.exs -- "the Never list keeps the person's own acts"
- [ ] 3.2 {person: person/001-a-person-adds-the-first-person.md} A person adds the first `person_gated:` entries (the eight loop commands of `coding-loop/FR-195`) and any `standing_permissions:` to the `openspec:` section of `.gatehouse.exs`, after task 1.3 lands the settings. Verify `mix openspec.check` and `mix gatehouse.openspec.gate_export` exit 0 and the exported JSON lists the entries. {tier: standard}
  {no-behavior: a settings edit by the person}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate run-a-person-gated-command-after-a-chat-answer --strict`; verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
