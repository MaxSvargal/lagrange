## Context

Postmortems happen today only when the owner asks in a chat. The loop and the lanes open a new change per symptom, and each change is reviewed alone, so the reviewer sees one green patch, not the fifth patch of one cause. The tree already holds what a count needs: every change has `created:` in `.openspec.yaml`, and every change cites the requirement ids it narrows or extends.

## Evidence

1. On `/srv/git/lagrange.git` main `8878b5c55`, 2026-11-29: `grep -l 'coding-loop/FR-446'` over `openspec/changes/*/{proposal,design}.md` and `specs/*/spec.md` gives 7 changes, created 2026-11-14 (the requirement's own), then 11-19, 11-20, 11-26, 11-28 (three).
2. `git log --since=2026-11-15 --grep='without the gate'`: 7 merges. `00091ef34` (lgslotbuild-1128, warm package seeds) and `8878b5c55` (lgslotdirt-1129, orphan package builds in slots) carry warm or slot code.
3. `git log --since=2026-11-15 --no-merges --name-only -- 'packages/*/lib/**.ex'`: `runner.ex` 62, `watch.ex` 47, `mix/tasks/lagrange.loop.ex` 43, `gatehouse/tests/lanes.ex` 36, `gatehouse/gates.ex` 36, `lagrange/loop/config.ex` 21, `lagrange/loop/status.ex` 20, `heavy_run/queue.ex` 18, `gatehouse/config.ex` 15, `tests/closure.ex` 13. Over the same window, 35 of 2503 commit subjects carry an incident word.
4. 2026-11-29, this lane: `mix gatehouse.openspec.id_next coding-loop --count 4` in a worktree of the bare mirror printed `coding-loop/FR-1886` to `FR-1889` and "claims not shared: no remote for id claims". `lane/lglaneresume-1129` already held 1886 and 1887, `lane/lgdrafts4-1129` and `train/train202-1129` held 1888 and 1889, and `lane/lgroute178-1129` held `testing/FR-1616`, also printed. A worktree of the bare repository has no `server` remote (`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex:17`), so it never reads the `refs/ids/*` the same repository holds, which went up to `coding-loop/FR-1903`. Lane reports had named lane-held ids colliding unseen before.

## Goals / Non-Goals

Goals: the third change on one cause within two weeks is stopped for a written why, and the decision to redesign or patch is recorded. Non-goals: the proposal's.

## Decisions

- **D1. Ids, not words.** A requirement id is the stable name of a behaviour, and changes cite it by convention. Three new changes in 14 days on one id means the behaviour keeps failing or keeps being reshaped. Either way a person should see why.
- **D2. Files only through hotfixes.** Ungated hotfix merges are the clearest incident signal in git: their subject says "without the gate". Two on one library file in 14 days is a finding. Ordinary churn is not.
- **D3. Report, do not block a person.** The check makes an agent's draft red until it has a postmortem, so agents write one. A person's approval prints the notice and goes through (CLAUDE.md, the user rule).
- **D4. One counting module.** `mix openspec.check`, `mix gatehouse.openspec.recur` and the health pass call the same function over the checkout, so all three print the same counts.
- **D5. A postmortem has a fixed shape.** The headings are `Attempts` (one line each: change, date, what proved it, why it did not hold, with host evidence), `Root cause`, and `Decision: redesign|patch` with one reason. The check verifies that each earlier change the count found is named under `Attempts`.

## Risks / Trade-offs

- [A capability rename cites an id many times without a fault] -> a `## Postmortem` reading `Decision: patch, no fault: <reason>` satisfies the check in one line.
- [Thresholds too low or too high] -> 3 changes and 2 hotfixes in 14 days, as limits `recur_changes: 3`, `recur_hotfixes: 2`, `recur_days: 14`, measured again by the weekly review (`review-the-platform-on-a-schedule`).
