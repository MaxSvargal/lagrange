## 1. The bounded forward log (`deployment/FR-2021`)

- [ ] 1.1 Write `deployment/FR-2021/S1` to `S3` in `packages/lagrange_host/test/loop_host_mirrors_test.exs` over the scratch mirror converge of the file; S1 and S3 are red on the base (the base logs every `=` line and never rotates). Then change `post-receive.j2`: the push's porcelain output and its error output are read apart, an awk pass writes the summary line, drops `=`, `To` and `Done` lines and keeps the rest, and a `forward.log` past 10485760 bytes is cut to its newest 10485760 bytes as `forward.log.1` before the forward. Fault-injection plan: keep the `=` lines (caught by S1); count a `!` line as pushed (caught by S2); move the whole log to `forward.log.1` without cutting it (caught by S3). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test --only local_play test/loop_host_mirrors_test.exs` green in a scratch container or on a host without `/etc/lagrange/host-converged`.

## 2. Gates and the host

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate bound-the-mirror-forward-log --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
- [ ] 2.2 {needs: host dev2} {no-behavior: a measurement} After the converge on 130, push once to `/srv/git/lagrange.git` and record the sizes of `forward.log` and `forward.log.1` and the host disk use in this task, against 4.2 GB and 97%. {after: 1.1} {tokens: 5000} {tier: standard}
