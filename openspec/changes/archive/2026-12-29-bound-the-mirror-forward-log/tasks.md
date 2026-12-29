## 1. The bounded forward log (`deployment/FR-2021`)

- [x] 1.1 Write `deployment/FR-2021/S1` to `S3` in `packages/lagrange_host/test/loop_host_mirrors_test.exs` over the scratch mirror converge of the file; S1 and S3 are red on the base (the base logs every `=` line and never rotates). Then change `post-receive.j2`: the push's porcelain output and its error output are read apart, an awk pass writes the summary line, drops `=`, `To` and `Done` lines and keeps the rest, and a `forward.log` past 10485760 bytes is cut to its newest 10485760 bytes as `forward.log.1` before the forward. Fault-injection plan: keep the `=` lines (caught by S1); count a `!` line as pushed (caught by S2); move the whole log to `forward.log.1` without cutting it (caught by S3). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test --only local_play test/loop_host_mirrors_test.exs` green in a scratch container or on a host without `/etc/lagrange/host-converged`.
  Verified: the file 12 passed with `--include local_play`, `flock` by a stand-in on macOS. The code was on main; S1 and S3 were red there because a first push to an empty target exits 1 with nothing sent, which the hook now reads as nothing to send.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:182 -- the awk pass keeps the `=` lines
  Caught-by: packages/lagrange_host/test/loop_host_mirrors_test.exs:370 -- "a forward logs one summary line and the refs it changed, and an up-to-date ref leaves no line"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:184 -- a `!` line counts as pushed
  Caught-by: packages/lagrange_host/test/loop_host_mirrors_test.exs:393 -- "a rejected ref leaves its line and the count"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:55 -- the whole log becomes the old copy, uncut
  Caught-by: packages/lagrange_host/test/loop_host_mirrors_test.exs:424 -- "a log past 10 MB keeps its newest 10 MB as the one old copy and starts again"

## 2. Gates and the host

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate bound-the-mirror-forward-log --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 2.2 {needs: host dev2} {no-behavior: a measurement} After the converge on 130, push once to `/srv/git/lagrange.git` and record the sizes of `forward.log` and `forward.log.1` and the host disk use in this task, against 4.2 GB and 97%. {tokens: 5000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
