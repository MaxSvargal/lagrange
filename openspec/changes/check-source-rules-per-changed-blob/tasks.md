## 1. Measure

- [ ] 1.1 Measure one cold and one warm run of each of the six steps on the idle check host and record them in `docs/agents/measurements.md` (`gates/FR-063`).

## 2. Per-blob keys

- [ ] 2.1 `source_rules`, `tree_guards` and `prompt_names` check only the files whose (blob sha, rule set hash, tool version) has no cache entry (`gates/FR-063`).
- [ ] 2.2 `registries` and `boundary.packages` key their pass by the blobs of the globs they read; `gettext` extracts only when a file with gettext calls changed (`gates/FR-064`).

## 3. Oracle

- [ ] 3.1 `prepush` runs the six steps cold; a warm and cold verdict that differ are recorded as a key defect (`gates/FR-065`).
- [ ] 3.2 Replay 50 lane trees: warm verdicts equal cold verdicts; on a one-file change the six steps take at most 20% of their cold time (`gates/FR-063`).
