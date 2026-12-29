## 1. The target trusts its primary (`deployment/FR-9179`)

- [x] 1.1 Write `deployment/FR-9179/S1` in `packages/lagrange_host/test/loop_host_msgcheck_hook_test.exs` over a real bare mirror and real pushes; the listed forwarder's row is red on the base. Then end `lagrange-msgcheck-pre-receive` with exit 0 once the guard admits a listed forwarder. Fault-injection: drop the `exit 0` (caught by the first row); skip the check for any `lagrange-forward` option (caught by the third and fourth rows). {tokens: 20000} {tier: standard}
  Verify: `mix test test/loop_host_msgcheck_hook_test.exs` in `packages/lagrange_host`.
  Implemented on lane lgfwdstorm-1213 and left unticked while the change is a draft.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive -- the `exit 0` after a listed forwarder is admitted is dropped, so its push is judged again
  Caught-by: packages/lagrange_host/test/loop_host_msgcheck_hook_test.exs -- "a target's listed forwarder is not judged again, a direct push is"

## 2. One coalesced forward under a timeout (`deployment/FR-9178`)

- [ ] 2.1 Write `deployment/FR-9178/S1` to `S3` in `packages/lagrange_host/test/loop_host_forward_target_test.exs` (`local_play`, a converge of `mirrors.yml` forwarding to a local bare target). Then change `post-receive.j2`: the mark, the `flock -n` drain loop, `timeout` on each git call, `refused: timeout` in `forward.state`, and the `forward-refused-ID` streak; add `lagrange_forward_timeout_s: 300` to the role defaults. Fault-injection: drop `flock -n` (S1 pushes while locked); drop `timeout` (S2 waits 60 s); never remove the streak (S3's fourth row). {tokens: 60000} {tier: standard}
  Verify: `mix test --only local_play test/loop_host_forward_target_test.exs` in `packages/lagrange_host` on a seat with Ansible.
  Implemented on lane lgfwdstorm-1213 and left unticked while the change is a draft.

## 3. The alert (`deployment/FR-9180`)

- [x] 3.1 Write `deployment/FR-9180/S1` and `S2` in `packages/lagrange_host/test/loop_host_forward_target_test.exs` over the collector with stubbed `systemctl` and `journalctl`, and `S3` in `packages/lagrange_loop/test/lagrange/loop/health_pass/forward_test.exs`. Then add the collector's `forwards` step, the three variables rendered into `lagrange-health.service`, and the `forward:refused:` finding of `Lagrange.Loop.HealthPass.Units`. Fault-injection: compare with `-gt` instead of `-ge` (S1's third row); drop the person flag (S3). {tokens: 30000} {tier: standard}
  Verify: the two test files above.
  Implemented on lane lgfwdstorm-1213 and left unticked while the change is a draft.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- the refusal count compared with `-gt` instead of `-ge`
  Caught-by: packages/lagrange_host/test/loop_host_forward_target_test.exs -- "the collector names a target refused three times in a row or refused for over the bound, no other"

## 4. Gates and the hosts

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix openspec.check` and the lane's precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
- [ ] 4.2 {needs: host 130, host 178} {no-behavior: a converge and a measurement} Converge `loop_host` on 130, then on 178. Remove the hand stopgap on 130 when the converge replaces `/srv/git/resher.git/hooks/pre-receive`. Record 130's load, its hung `pre-receive` count and RESHER main on both hosts 5 min after the next push. {after: 1.1, 2.1, 3.1} {tokens: 5000} {tier: mechanical}
