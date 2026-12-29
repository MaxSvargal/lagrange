## 1. The serve unit

- [x] 1.1 Write `deployment/FR-2626/S1` first in `packages/lagrange_host/test/loop_serve_test.exs` and `S2` in `packages/lagrange_host/test/lagrange_serve_script_test.exs`; both red on the base. Then add `ConditionFileIsExecutable`, `StartLimitIntervalSec=600` and `StartLimitBurst=5` to `templates/serve.service.j2` and a `restart` that runs `systemctl reset-failed` first to `files/lagrange-serve` (design D1). {tokens: 30000} {tier: standard}
  Verify: `mix test test/loop_serve_test.exs test/lagrange_serve_script_test.exs` in packages/lagrange_host, both files passed (35 tests with the key and bare-checkout files); S2 first failed on its own name, whose apostrophe the sourced `serve.conf` path could not carry, and passed renamed.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve -- removed the `reset-failed` call from `restart` in `lagrange-serve`.
  Caught-by: packages/lagrange_host/test/lagrange_serve_script_test.exs -- deployment/FR-2626/S2 (the systemctl log held only `restart`).

## 2. The shared keys

- [x] 2.1 Write `deployment/FR-2627/S1` first in `packages/lagrange_host/test/loop_host_key_owner_test.exs`, its oracle a `0640` key its own user owns that `ssh-keygen -y` refuses as unprotected; red on the base (the tasks name the mirror owner). Then add `lagrange_loop_key_owner: lagrange-keys`, create it in `tasks/group.yml` as a `nologin` system account, append the mirror owner to the loop group, and own the fleet, check-host and forward keys by it (design D2); the local-play tests set the key owner to their own user. {tokens: 30000} {tier: standard}
  Verify: `mix test test/loop_host_key_owner_test.exs test/loop_host_fleet_test.exs` in packages/lagrange_host, 1 passed; `loop_host_fleet_test.exs` and the other 44 edited files are `:local_play`, excluded on a host without `ansible-playbook`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/fleet.yml -- set `owner: "{{ lagrange_loop_mirror_owner }}"` back on the fleet key task.
  Caught-by: packages/lagrange_host/test/loop_host_key_owner_test.exs -- deployment/FR-2627/S1.

## 3. Gates

- [x] 3.1 Run `openspec validate stop-the-serve-crash-loop-and-the-shared-key-refusal --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`, converge the loop host role on 178, then `systemctl daemon-reload` and `systemctl reset-failed lagrange-console-serve.service`. Verify each exits 0, the unit is inactive (condition failed) rather than restarting, and `stat -c '%U %G %a' /etc/lagrange/fleet.key` reads `lagrange-keys LOOPGROUP 640`. {no-behavior: gate runs and a converge} {tokens: 5000} {tier: gate} {no-behavior: moved to verify-finished-changes-on-their-hosts}
