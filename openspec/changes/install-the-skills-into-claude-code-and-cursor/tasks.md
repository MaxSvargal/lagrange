The work below is built and its evidence recorded on the lane branch. The boxes stay open while the change is a draft (`mix gatehouse.openspec.status` refuses a draft with ticked work); tick them on approval.

## 1. The install

- [ ] 1.1 Write `coding-loop/FR-128/S1`, `S2` and `S3` first in `packages/gatehouse_openspec/test/skills_install_test.exs`, then add `Gatehouse.OpenSpec.SkillsInstall` and `mix gatehouse.openspec.skills`: copy every file under `priv/claude_plugin/skills/` into `.claude/skills/` (claude, or both agents) or `.cursor/skills/` (cursor alone), record each SHA-256 in `.gatehouse/skills.json`, and write nothing on a rerun; verify the three scenarios and that an unknown agent is refused before anything is written; oracle: writing a `.cursor/skills/` copy beside `.claude/skills/` for both agents fails S1.
  Verify: `cd packages/gatehouse_openspec && mix test test/skills_install_test.exs` 14 of 14. MEASURED 2026-11-05, Claude Code 2.1.280: in a scratch HOME, `mix gatehouse.openspec.skills --agents claude,cursor --scope user` wrote 5 files under `.claude/skills/`, a rerun printed "skills: nothing to write", and `claude -p --setting-sources project` listed `lagrange-orchestrator` in its init skills while an empty directory listed none; after `give-each-loop-role-a-versioned-skill` merged, a fresh scratch HOME got all three skills (`lagrange-orchestrator`, `lagrange-reviewer`, `lagrange-lane-protocol`), `--check` printed "skills: no drift", and the `claude -p` init event listed all three; `claude plugin validate .claude/skills` passed. Cursor is checked by layout only (the frontmatter `name` equals the folder, `description` is present); `cursor-agent` needs a login and was not run.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- targets/2 takes every agent's skills folder, dropping `agent == :claude or :claude not in agents`
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs:44 -- "both agents get one copy in .claude/skills, recorded by SHA-256"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- removed the `recorded == wanted_sha -> state` clause of visit/4
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs:83 -- "a rerun writes nothing"

## 2. Never overwrite

- [ ] 2.1 Write `coding-loop/FR-129/S1`, `S2` and `S3` first, then report a target with no record as `foreign` and one whose SHA differs from the record as `edited`, leave both, and exit non-zero; update a copy whose SHA still matches the record; verify the three scenarios; oracle: a hand-edited installed file overwritten by a shipped update fails S1.
  Verify: `cd packages/gatehouse_openspec && mix test test/skills_install_test.exs`; in the scratch HOME a hand edit made `--check` raise "edited .claude/skills/lagrange-orchestrator/SKILL.md".
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- removed the `sha(kind, current) != recorded -> report(state, :edited, key)` clause of visit/4
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs:101 -- "a hand-edited installed file is reported, not clobbered"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- removed the `recorded == nil -> report(state, :foreign, key)` clause of visit/4
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs:115 -- "a file someone else put there is reported as foreign and left"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- visit/4's last clause reports `:edited` instead of writing `:updated`
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs:129 -- "a shipped update reaches an untouched copy"

## 3. Check and uninstall

- [ ] 3.1 Write `coding-loop/FR-130/S1`, `S2` and `S3` first, then add `--check` (reports `missing`, `outdated`, `edited` and `foreign`, writes nothing) and `--uninstall` (removes each recorded target whose SHA still matches, prunes empty folders, keeps edited ones in the record, deletes an empty record); verify the three scenarios; oracle: an uninstall that removes every recorded file fails S3.
  Verify: `cd packages/gatehouse_openspec && mix test test/skills_install_test.exs`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- uninstall/3 removes a target whatever its SHA (`true ->` for the matching clause)
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs:184 -- "uninstall keeps an edited file"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- removed the `:edited` clause of visit/4
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs:153 -- "drift is named, not fixed"

## 4. The loop's MCP entry

- [ ] 4.1 Write `coding-loop/FR-131/S1`, `S2` and `S3` first, then add the `lagrange-loop` entry `{"command": "mix", "args": ["lagrange.loop", "mcp"]}` to `.mcp.json` (claude) and `.cursor/mcp.json` (cursor) at project scope when `Mix.Tasks.Lagrange.Loop` loads, keeping other servers, recorded and checked like a file; at user scope print the `claude mcp add` line instead; verify the three scenarios and the user-scope note; oracle: writing the entry when the loop does not load fails S2.
  Verify: `cd packages/gatehouse_openspec && mix test test/skills_install_test.exs`. Deferred: a live MCP handshake waits for `mix lagrange.loop mcp` (drive-a-loop-from-a-chat-within-limits); until then the entry is checked by its JSON only.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- targets/2 writes the MCP entry when `opts[:scope] == :project`, dropping `and opts[:loop?]`
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs:226 -- "no loop, no entry"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- removed the `recorded == nil -> report(state, :foreign, key)` clause of visit/4
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs:235 -- "a person's own entry is reported as foreign and left"

## 5. Docs

- [ ] 5.1 Document the command in the package `README.md`, add a `CHANGELOG.md` Unreleased entry, and add one line to the orchestrator skill's `SKILL.md` on installing it into Cursor; verify `ops/test/orchestrator_skill_names_test.exs` passes with the new `mix gatehouse.openspec.skills` name; oracle: a misspelled task name in that line fails the name check.
  Verify: `cd ops && mix test test/orchestrator_skill_names_test.exs` 8 of 8.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md -- misspelled `mix gatehouse.openspec.skills` as `mix gatehouse.openspec.skillz`
  Caught-by: ops/test/orchestrator_skill_names_test.exs:38 -- "the shipped skill passes"
