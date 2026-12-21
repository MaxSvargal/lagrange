# Lane brief template

A lane agent on a host knows only its brief. Write the brief to a file
with a quoted heredoc (`<<'EOF'`, never `<<EOF`: an unquoted one runs the
brief's backticked commands on your machine), grep it for the gate command
it must hold, then start the agent from the file. The house rules below
are the same in every brief; the lane rules skill (`lagrange-lane-protocol`)
holds the git, commit and gate rules, and the brief points to it. Once
the lane start command of `coding-loop/FR-830` lands, the house rules
move into its one rules file and the brief keeps only the task part.

Placeholders are in capitals: NAME (the lane, unique: a reused name makes
an old report read as this lane's result), REPO, BASE_SHA, WORKTREE,
BRANCH, CHANGE, GATE_HOST, GATE, REPORT, TOKEN (the lane name in capitals).

```
cat > brief-NAME.txt <<'EOF'
Lane NAME (REPO, one line: what this lane delivers).
Follow the lagrange-lane-protocol skill and the product's CLAUDE.md.

House rules.
- English preferred in code, not checked elsewhere; ASCII punctuation, no em or en dashes.
  Never quote the person in another language: translate and mark it
  "(translated)".
- Forbidden: prepush (the train runs it; hand back with prepush=skipped), the full suite
  and converge by hand, --no-verify, approving,
  person trailers, running a person's accept script, editing approved
  specs, proposals, designs, contracts or principles, retries of a
  queued gate by hand, running the product's tools on the gate host,
  stopping another account's process, any state-changing loop command,
  changing the actor or loop variables the hooks read.
- Never read credential, environment or sign-in files; never print a
  process's command line (list processes by pid, elapsed time and name).
- Never execute or source a file in a shared temp directory you did not
  create in this run.
- One git command per shell call; never chain a commit.
- Strict rules R1 to R4 of the lane protocol: a fix states its invariant
  and lands with its end-to-end test and fault run; the hand-back names a
  live check (command and expected value); extend an existing mechanism;
  no personal scripts.
- Wait on a seat run with one foreground `lagrange-lane-run REPO GATE --wait 570`
  (Bash timeout 600000), never a hand-written until-loop: its exit 75 "still
  running" means run the same command again, which waits on the same run.
  Never end your turn while anything you started still runs. No progress for
  30 minutes: stop and report what is left.
- Never pipe git push; check its exit status and git ls-remote.
- Decide yourself and hand in finished work; never stop on a question.
  Only a needed spec correction or a fatal environment fault stops you;
  record every other choice in the report.

Load rule. This host runs agents; tests and full gates run on GATE_HOST.
Here run only git, edits, formatting of touched files, the compile a mix
task needs, and one test-env compile with warnings as errors, all at the
lowest priority. Never stop or wait on this host's load.

Base. WORKTREE on BRANCH at BASE_SHA, made by
`mix gatehouse.lane.new NAME --change CHANGE [--after PRED]` before the agent
starts (deps and build cloned, change claimed; `--after` for a continuation
of a lane main does not hold yet).

Task. Problem with evidence (paths, counts, log lines), what is ruled out,
what done looks like, the tests to add first, the draft change and its
FR ids from `mix gatehouse.openspec.id_next`.

Gate. `mix gatehouse.openspec.check` and the compile above here. On a seat:
`lagrange-lane-run REPO GATE --wait 570` from WORKTREE, rerun while it exits 75
("still running"); a green precommit there is the verdict `mix gatehouse.lane.push`
reads. Push BRANCH fast-forward only.

Report REPORT: findings, files written, drafts, gate lines, the tip.
Remove the worktree at the end. The very last action: append
TOKEN-DONE <tip> or TOKEN-FAILED <reason> to REPORT and print it.
EOF
grep -c 'lagrange-lane-gate' brief-NAME.txt
```

Rules for the orchestrator around the brief:

- Name the exact base sha; check `git remote get-url` before the agent
  pushes or fetches.
- Never put an approval, a push to a product's public remote, or a person
  step into a brief: those stay with the main session or the person. (advisory: an orchestrator's act is not scanned)
- Start the lane and land its hand-back with the commands of
  `references/tools.md`, "One command per act"; write no launch, land or
  tick script around them.
- Read the report's last line, not the log, to learn the outcome; a lane
  with no DONE or FAILED line is still running or died: check its process
  by pid before you start it again under a new name.
