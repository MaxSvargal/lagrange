## 1. Where the proof runs

- [ ] 1.1 Write `deployment/FR-1526/S1` and `S2` first in `packages/lagrange_host/test/loop_host_green_proof_test.exs` (render the role's tasks over an inventory with and without a check-host entry); S1 is red on the base. Then change role `loop_host`: `tasks/account.yml` task "The nightly whole proof of every prepush repository" gains the check-host condition; `tasks/green_full.yml` gains a task "The nightly proof units are gone where the host proves no green" (units absent, timer disabled through the user manager, as its task "The user manager stops the old green units, reads the units and runs the timer" does); `defaults/main.yml` gains the check-host flag next to `lagrange_loop_green_full_schedule`. Oracle: a role that only skips the include leaves the old units on 130 and fails S1. Fault-injection plan: keep the timer link (caught by S1), drop the units on the check host (caught by S2). {tokens: 50000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_green_proof_test.exs test/loop_host_check_hosts_test.exs` green, S1 red on the base.

## 2. Fetch, prove, push green

- [ ] 2.1 After 1.1, write `deployment/FR-1527/S1` and `S2` first in `packages/lagrange_host/test/loop_host_green_proof_test.exs` over two bare repositories in a temp dir and a stub prepush helper; both are red on the base. Then change `files/lagrange-green` (fetch, prove, leased push) and `templates/lagrange-green-full.service.j2` (pass the mirror URL on a check host). Change `tasks/check_hosts.yml` with a task "The check host's green push key, accepted by the mirror for refs/heads/green only", and `tasks/mirrors.yml` with a task beside "A row with forward, canary or a check host gets the post-receive hook, any other none": a pre-receive that refuses any other ref from that key (a new template beside `templates/post-receive.j2`). Oracle: an `update-ref` in the local copy passes the move and fails S1's forward check. Fault-injection plan: push without a lease (caught by S2), move the local copy's green only (caught by S1). {tokens: 70000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_green_proof_test.exs test/loop_forward_key_row_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `ops/scripts/ansible-lint.sh` and `openspec validate prove-green-only-on-the-check-host --strict`, then one 178 lane gate. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
