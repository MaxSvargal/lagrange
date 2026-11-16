## Context

See proposal.md, Why. `commit-msg-repair` is POSIX sh with one awk program
(`verification/FR-1100`); it capitalises, drops a final period and rewraps
body runs at 72, and never refuses. The commit-msg check then refuses a
subject over 72. RESHER's `protected_paths.sh` passes the command text to
`shell_writes.awk`, which builds regexes from parts of the text; a `\[`
makes awk exit "nonterminated character class" and the hook denies. The
Lagrange plugin's hooks are precommit, actor-env, format-on-edit,
scoped-tests, background-gate and SessionStart; read-only paths are judged
only at commit time by the `readonly` gate step.

## Goals / Non-Goals

**Goals:** no refusal of a correct command or message; the same protection
for read-only paths, judged before the write.

**Non-Goals:** a full shell parser; judging writes by programs the command
starts (a script that writes a file is judged by the commit-time
`readonly` step, as today).

## Decisions

- **D1. Fold, do not truncate.** Moving the tail to the body keeps every
  word, as FR-1100 promises; " ..." and "..." mark the cut the way web
  views of git hosts show a long subject. Column 68 leaves room for " ...".
  *Alternative:* refuse with a suggested subject. Rejected: that is the
  refusal that cost 18 amends.
- **D2. Tokenize in Elixir, not awk.** The guard is a small escript in
  `gatehouse_openspec` (the plugin's other hooks already call mix tasks).
  It splits words by POSIX quoting (single, double, backslash), splits on
  `;`, `&&`, `||`, `|` and newlines, and reads redirection targets (`>`,
  `>>`, `>|`, `&>`, `2>`), and the targets of `tee`, `cp`, `mv`, `rm`,
  `install`, `ln`, `touch`, `truncate` and `sed -i`. No regex is built from
  command text, so no input can crash it. *Alternative:* fix the awk.
  Rejected: building patterns from untrusted text is the fault class.
- **D3. Resolve, then compare.** A target is resolved against the command's
  working directory and, for a `cd DIR &&` prefix, DIR; `git -C DIR` and
  `(cd DIR && ...)` likewise. It is compared with the repository's
  `readonly:` list from `.gatehouse.exs` (`verification/FR-1003`).
- **D4. Unknown means literal.** A target with `$VAR`, `$(...)` or a glob
  is judged by its literal text: denied when the text contains a read-only
  path, else allowed. Over-denial was 22 of the 78 refusals; a computed
  write into a read-only path is still caught by the commit-time step.
- **D5. Adoption by products.** The plugin guard reads each product's own
  list, so RESHER can drop its fork; RESHER does so by its SCR, since its
  hooks are protected there.

## Edge cases

- **Concurrent hooks:** the guard is stateless.
- **A heredoc:** its body is data, not a target; only the redirection of
  the heredoc command is judged.
- **Wrong classification:** a denial names the target and the read-only
  entry, so a false one is visible and becomes a test case.
- **Host reboot, stale mirror, partial batch, notifications lost:** not in
  this path.

## Reuse record

- `commit-msg-repair` and `commit_msg_repair_test.exs`
  (`verification/FR-1100`): extended.
- `.gatehouse.exs` `readonly:` and the `readonly` gate step
  (`verification/FR-1003`): the list and the backstop.
- RESHER's `protected_paths.sh` and `shell_writes.awk`: read for the
  target list; not adopted, because of D2.
- The plugin's `hooks.json` and its existing hook runner.

## Risks / Trade-offs

- [A writing command not in the D2 list] -> the commit-time `readonly` step
  still refuses the commit; the list grows by test case.
