## 1. Owner decisions

- [x] 1.1 {no-behavior: a recorded owner decision} Approve the reverse hand-off before a remote start, or name another route.
  - Decided: the operator approved the reverse hand-off, 2026-11-23 ("apply all").

## 2. Reverse hand-off

- [x] 2.1 Return a workspace's entries to the platform account before `start_or_launch/2` places the sandbox on a remote gateway; oracle: a workspace with a 0600 file owned by a sandbox uid starts on a gateway that sees it as the platform account.
  Verify: `mix test packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_reclaim_test.exs` 2 passed; shellcheck clean on host 217 (45a07cf91, e76d83994).
- [x] 2.2 Name an unreadable environment file in the start's failure detail; oracle: the operation record of a start whose env file is unreadable names that file.
  - Verify: `mix test test/lagrange/hosting/env_file_test.exs test/lagrange/hosting/credentials_test.exs` from packages/lagrange_hosting, 9 passed.
  - Fault-injection: restore the bare `. file` in `EnvFile.source_optional/3`.
  - Caught-by: `Lagrange.Hosting.EnvFileTest`, "the start script exits 2 and names the file".
