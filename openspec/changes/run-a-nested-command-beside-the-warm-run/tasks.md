## 1. A nested command stays beside its run (`deployment/FR-12263`)

- [x] 1.1 Call the real mix for a command a live run in the warm checkout starts there (`deployment/FR-12263/S1`, `S2`). {tokens: 15000} {tier: standard}
  Verify: `mix test test/loop_host_mix_local_test.exs test/loop_host_mix_test.exs` in `packages/lagrange_host` on Linux.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the nested command goes the whole route, as before
  Caught-by: packages/lagrange_host/test/loop_host_mix_local_test.exs -- "a mix the run in the warm checkout starts runs beside it, no seat asked"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the life of the run is not looked at
  Caught-by: packages/lagrange_host/test/loop_host_mix_local_test.exs -- "a mix outside the warm checkout, or of a run that ended, asks for a seat"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- a host with no warm checkout is not looked for
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- "with every slot taken and no room, a converge's setup starts at once and ends"
