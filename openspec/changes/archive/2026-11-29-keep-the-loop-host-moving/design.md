## Decisions

### D1. The `source_rules` memory row holds the loop host's cold peak

`ops/baselines/memory.tsv` held `source_rules` at 36 MB, recorded on a Mac whose source-rules cache
was warm. A loop slot on 217 scans the whole tree with a cold cache and peaked at 191 MB
(loop bfc250d9, task 1.2, 2026-11-28); the memory hold then turned the step red with a person's
fix, and the run parked as a person item. The row is raised to 240 MB, the cold peak with room for
the tree's growth. The memory hold stays as it is.
