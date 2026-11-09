## 1. Remote verification

- [ ] 1.1 Add `verify_host` to the host profile and a remote form of the gate runner that returns the output and exit code unchanged. Verify: a test with a stub SSH command asserts the exit code and output pass through, and an unreachable host stops with the fix.
- [ ] 1.2 Route a loop agent's `precommit`, `test` and `prepush` through it when the profile names a host. Verify: the stub records the three commands.

## 2. The mirror base

- [ ] 2.1 Make lane start fetch the mirror and branch from its tip. Verify: a test with a mirror ahead of the local branch starts the lane at the mirror's tip.
- [ ] 2.2 Refuse a lane base that is a local-only commit unless `--base local` is given. Verify: both cases in a scratch repo.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate verify-loop-work-on-the-server-and-start-loops-from-the-mirror --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
