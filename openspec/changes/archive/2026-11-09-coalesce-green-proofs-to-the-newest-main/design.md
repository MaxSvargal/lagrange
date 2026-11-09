## Context

`supersede-an-older-green-proof` cancels the proof when `main` descends from the proven sha. With a proof longer than the gap between landings it cancels every proof, so `green` starves.

## Decisions

### D1. Never cancel; coalesce after the proof

The wait loop is a plain `"$helper" --wait SHORT`. A person's cancel still returns 130 and writes the marker. The poll, its setting and the cancel call are deleted.

### D2. Re-check inside the script

The existing outer loop re-reads `refs/heads/main` at its top, skips a tip with a verdict (green at or past it, or the marker naming it) and otherwise proves it. After a proof passes and `green` moves, the script returns to that top when `main` is not the sha just proved, so the newest tip is proved next and every sha between is skipped. A systemd path unit does not fire for a request written while its service ran, so this cannot be left to the unit.

A failed proof writes the marker for the proven sha and returns to the top as well, so a main that moved during it, often carrying the fix, is proved without another push. When main is still the failed sha the verdict skip stops the loop and the run exits 1. A start refusal, a green that is not an ancestor and an `update-ref` error still write the marker and exit.
