## 1. Classifier

- [ ] 1.1 Add `Gatehouse.OpenSpec.ScrDelta.classify/3` and the `openspec: [scr_rules:]` setting; verify `verification/FR-1190/S1` to `S3`. Oracle: platform-provided and dependency-declared additions are `generic-extension`; a money, isolation, security, data-loss or removal delta is `person-only` even beside a generic one.

## 2. Rule decision and evidence

- [ ] 2.1 Make `Inbox.entries/2` address a `generic-extension` change request to the orchestrator and drop it from `PersonQueue`; verify `verification/FR-1191/S1`.
- [ ] 2.2 Write `## Delta` and the rule `## Decision` in the SCR, and add the check that re-derives them; verify `verification/FR-1191/S2`, `S3`.

## 3. Promotion

- [ ] 3.1 Add the promotion step that drafts a platform change and adds it to `depends_on`; verify `coding-loop/FR-323/S1` to `S3`.

## 4. Metric

- [ ] 4.1 Count `scr_by_rule` and `scr_to_person` in `Metrics.Outcomes` and print them in the report; verify `verification/FR-1192/S1`.
