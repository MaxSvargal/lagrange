## 1. Rows

- [ ] 1.1 Write event and task rows, tag product-facing tasks, and regenerate snapshots; verify `platform/FR-099/S1` and `S2`; oracle: an existing `events/0` entry removed fails the gate.

## 2. Impact

- [ ] 2.1 Add `covers:` to the upgrade step and fill it for existing upgraders; verify a test reading them.
- [ ] 2.2 Add `--dry-run`; verify `platform/FR-100/S1`; oracle: on Reelsberry from a real earlier pin, the listed rows match what the last upgrade changed.

## 3. Window

- [ ] 3.1 Add the window to `Api.problems`; verify `platform/FR-101/S1` and `S2`, and `mix prepush`.
