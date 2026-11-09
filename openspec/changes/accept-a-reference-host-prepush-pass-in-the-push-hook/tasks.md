## 1. The note

- [ ] 1.1 Write the signed note at the end of a passing `mix prepush` on the reference host. Verify: a test over a scratch repo reads the note back with tree sha, gates and host.
- [ ] 1.2 Add `Ops.PrepushNote.verify/2` against the reference host's public key. Verify: unit cases for valid, wrong tree, wrong key and altered body, graded by the result atom.

## 2. The hook

- [ ] 2.1 Make the push hook call `verify/2` before the gate and skip the run on `:ok`, printing the note. Verify: a scratch-repo push with a valid note runs no gate; each failing case runs the gate and prints the reason.
- [ ] 2.2 Add `LAGRANGE_PREPUSH=full`. Verify: with a valid note and the variable set, the gate runs.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate accept-a-reference-host-prepush-pass-in-the-push-hook --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
