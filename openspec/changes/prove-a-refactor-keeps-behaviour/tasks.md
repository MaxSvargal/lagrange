## 1. Record and compare

- [ ] 1.1 Add the test kit's tracing hook under `GATEHOUSE_BEHAVIOUR_RECORD`, `mix gatehouse.behaviour record` running the suite twice on the base, the drops by reason, and `compare` replaying on the working tree; verify `testing/FR-1004/S1`, `S2`, `S3` and `S4`; oracle: recording once instead of twice keeps S3's calls and fails S1 on a clock.

## 2. Rule

- [ ] 2.1 Report a rule over source directories without `behaviour: unchanged`, and run record and compare in `--check-rule` for such a rule; verify `verification/FR-1016/S1` and `S2`; oracle: matching the rule's paths literally against `lib` instead of the source directories misses S1's `lib/**`.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate prove-a-refactor-keeps-behaviour --strict`.
