## Decisions

- `ops/baselines/memory.tsv`: `complexity` rises from 13 to 200 MB. The step
  peaked at 188 MB once this change's diff reached `deps_audit.ex`; the base
  of 13 was recorded on a run that skipped it. The step only reports, so the
  row bounds its memory and holds nothing back.
