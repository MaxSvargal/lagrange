## 1. Engine

- [ ] 1.1 Add `on_bound: :park` to flows: a spent bound opens a gate with the last verdict, and deciding it resumes the step with a fresh bound; verify `engine/FR-561/S1` and `S2`; oracle: removing the declaration fails S1's run with `:verification_exhausted`.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate park-a-flow-on-a-spent-bound --strict`.
