## Evidence

- RESHER inbox triage `~/lanes/rsinbox-1128.md`, D3 and D4 (read-only copy on dev1): runs b3a5b7f5, a9c01e2f, 2e7cad5f refused by `protected_paths.sh`; loops 0db9e9ea and efca5434 named `origin/green`.
- `lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1246` (`bring_base/4`) and `lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/git.ex:61` (`start_point/3`).

## Decisions

- The runner merges, the coder resolves. A clean merge needs no turn; a conflicting one leaves the markers in the tree and resumes the coder with the ref name.
- The base name comes from one reader of `.gatehouse.exs`, the one the start path uses, so a product that changes its base changes both.
