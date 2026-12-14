## 1. The tip's choice

- [ ] 1.1 Write `deployment/FR-604/S7` to `S11` first in `packages/lagrange_host/test/loop_host_msgcheck_hook_test.exs`, over a real bare repository and real pushes; red while the hook ignores `.gatehouse.exs`. Then add `tip_allows` to `files/lagrange-msgcheck-pre-receive` and skip an updated ref whose tip allows. Verify: `mix test test/loop_host_msgcheck_hook_test.exs` in `packages/lagrange_host`, 11 passed. Deploy: converge the `loop_host` role on each mirror host. {tier: standard}
  Implemented on the lane msgcheck-1210 branch and left unticked while the change is a draft. Fault-injection: remove the `tip_allows "$new" && continue` line, and separately accept any `cyrillic:` setting as allow.
  Caught-by: S7 and S10 fail without the skip; S8 and S9 fail when any setting allows.
