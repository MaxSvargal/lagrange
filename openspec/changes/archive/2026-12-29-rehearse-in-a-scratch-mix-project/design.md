## Context

A rehearsal runs one real coder turn on a scratch repository, so the loop's prompts reach the coder unchanged. Those prompts order two Mix commands, and the scratch repository is not a Mix project.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61 as dev1, read only, from `/home/dev1/loops/logs/rehearse-f10e9a1e.log`, the session transcripts of the rehearsal slot `/home/dev1/rehearse/_loop/slots/lagrange-5b79e1f3/2` under `~/.claude/projects` (the default account's directory, so the turn ran on the account dev1) and the trainq events log.

- train26-1124: the turn (session 56849357) wrote `lib/a.ex`, ran `mix format; mix gatehouse.affected --since HEAD`, both failed, and it ended the turn with `partial: true` and `blocked: The checkout is not a Mix project: it has no mix.exs, so ...`. Task 1.1 parked, the loop ended `waiting`, exit 10, no record written.
- train24-1124, 71 minutes earlier (session 6ca3cb70): the same slot, prompt, model and commands, the same two failures. Its note said `partial: false` and named the missing `mix.exs` under `fragile`. The rehearsal converged.
- Of the 32 transcripts of that slot from 2026-11-18 to 2026-11-24, all 32 hold a failing ordered command, 3 ended `partial: true` (39910838, 6843036f, 56849357) and 3 set `blocked` (39910838, 99d12fb5, 56849357), each naming the missing Mix project.
- The account dev2 was not involved: its hold is of the directory `/home/dev1/.config/lagrange/claude/dev2`, which holds no sign-in. The load hold (59.2 over 40) is listed as a hold and did not stop the turn, which had ended.

Code read at Lagrange main 61469e52a: the scratch repository is written by `scratch!/2` (`lagrange@c5bd47342e:packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:426`), with `prepare: false`, so nothing else adds a project (`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:170`).

## Goals / Non-Goals

**Goals:** every command the coder's prompts order runs in the scratch repository and leaves the task's diff alone.

**Non-Goals:** see proposal.md.

## Decisions

### D1. A dependency-free Mix project with an alias

`scratch!/2` writes `mix.exs`, `.formatter.exs` and `.gitignore`, committed with the fixture. `gatehouse.affected` is a function alias that prints that the project has no tests to select and exits 0, which is what the real task reports for a project without tests.

Alternative rejected: a path dependency on gatehouse. Every rehearsal would compile it and its dependencies in a fresh slot build, minutes on a loaded host, to select no test.

Alternative rejected: leave the Mix lines out of the prompt of a rehearsal. The rehearsal then proves a prompt no coder gets.

Enforcement: `rehearsal_scratch_mix_test.exs` reads the ordered commands from `Prompt.system/0`, so a third ordered command fails it until the scratch project can run it.

## Risks / Trade-offs

- The alias is not the real `gatehouse.affected`. A rehearsal never graded that task, whose check is the stub `check/4`.

## Migration Plan

Land. A rehearsal runs the code of the branch it rehearses, so each train that contains this change uses it. Rollback: revert.

## Open Questions

None.
