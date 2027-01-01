## 1. Repair

- [x] 1.1 Make main green again: the proof of `ccaeb91f581a7dec0460e49e47a109b95336fd42` failed. Fix forward the cause the log names; never skip, quarantine or exclude a test, and never raise a timeout. Log: `prepush`.

  The log cannot be read here: no such file or directory; read it on the proving host.

  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:115 -- asked the queue with the shim's `mix` again: the start queued q1, read no id and started a run here too. Replayed on the script with stubs in a shell: the test is `:local_play`, which the focused run excludes.
  Caught-by: packages/lagrange_host/test/loop_host_prepush_route_test.exs:229 -- "a start behind the lagrange-mix shim reads its run id and starts no second run here": its `queued q1` assertion is what the replay broke.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:563 -- took out the live-run check of an admitted ticket: the ticket removed the live run's `.run` file and wrote no reason. Replayed the same way.
  Caught-by: packages/lagrange_host/test/loop_host_prepush_queue_test.exs:238 -- "a ticket admitted beside the live run of its commit gives its seat back and leaves that run's files": its no-room and `.run` assertions are what the replay broke.
