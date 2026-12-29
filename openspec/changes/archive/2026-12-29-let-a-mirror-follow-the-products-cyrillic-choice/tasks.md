## 1. The tip's choice

- [x] 1.1 Write `deployment/FR-604/S7` to `S11` first in `packages/lagrange_host/test/loop_host_msgcheck_hook_test.exs`, over a real bare repository and real pushes; red while the hook ignores `.gatehouse.exs`. Then add `tip_allows` to `files/lagrange-msgcheck-pre-receive` and skip an updated ref whose tip allows. Verify: `mix test test/loop_host_msgcheck_hook_test.exs` in `packages/lagrange_host`, 11 passed. Deploy: converge the `loop_host` role on each mirror host. {tier: standard}
  Code landed with lane msgcheck-1210 (d2404888ea). Verified: the file is 13 passed (S7 to S11 and the later scenarios of the same hook). The converge of the mirror hosts is not part of this tick.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive:88 -- the `tip_allows "$new" && continue` line removed
  Caught-by: packages/lagrange_host/test/loop_host_msgcheck_hook_test.exs:108 -- "a tip that chooses cyrillic allow passes Cyrillic messages, the choice's own commit too"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive:55 -- any `cyrillic:` setting allows
  Caught-by: packages/lagrange_host/test/loop_host_msgcheck_hook_test.exs:125 -- "no setting, forbid, a comment, another key, a longer name or two lists keep the check"
