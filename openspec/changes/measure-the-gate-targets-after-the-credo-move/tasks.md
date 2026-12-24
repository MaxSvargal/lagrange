## 1. Measure

- [ ] 1.1 With `run-fewer-quieter-gates-within-a-budget` archived, measure its five metrics on `main` by design D2 and record each as `MEASURED <date>` with the commit, the machine's scheduler count and the load average. Verify by reading the five records: each names its command, its number and its target. Oracle: a wall time taken right after a code change includes compilation and reads several times the warm figure, so the records must show the warm run that came first; a lines count over only the Credo checks leaves out the source rules that stayed and understates the total.

## 2. Decide

- [ ] 2.1 For each metric that misses its original target (1,200 AST rule lines; 0 unenforced rules), write a decision in this change's `design.md` by design D3, and, when the target is kept, file a draft change with `mix gatehouse.openspec.id_next` ids and a task to reach it. Verify that `design.md` holds one decision per missed target and that each filed change passes `openspec validate <change> --strict`. Oracle: confirming a relaxed target without naming the rules that cannot move restates the relaxation, so each confirmation lists those rules and their lines. {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix openspec.check` and `openspec validate measure-the-gate-targets-after-the-credo-move --strict`. Verify each exits 0.
