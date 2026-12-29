## 1. Owner decision

- [x] 1.1 {no-behavior: a recorded owner decision} Owner answer 2026-11-27 in chat ("Approved, pushed"): the export squashes root alone, the hand-off runs on the platform host (D1, D2); ex_sandbox v1.14.0 pushed by the owner the same day.

## 2. ex_sandbox

- [x] 2.1 {no-behavior: in the ex_sandbox repository; graded by its tests} The `:workspace` verb, the client's hand-off on the default gateway for a sandbox routed elsewhere, `workspace_handoff: :elsewhere`, and an error log for a hand-off refused where the gateway maps the uid (D2, D3); released as v1.14.0 (5e1f5eb); oracle: `test/gateway/routing_test.exs` and `test/hardening/workspace_handoff_test.exs` there.
  Verify: ex_sandbox `mix precommit` green; dropping the hand-off request turns `routing_test.exs` red (4/6).
- [x] 2.2 {no-behavior: a dependency pin} Move Lagrange's three `mix.exs` pins and `mix.lock` to v1.14.0.
  Verify: lagrange_hosting `test/lagrange/hosting/beam`, `gateway_unit_test.exs`, `sandbox_probe_test.exs` 84/84 green under it.

## 3. Hosting

- [x] 3.1 The remote gateway unit sets `EX_SANDBOX_WORKSPACE_HANDOFF=elsewhere` and the platform's does not; oracle: `sandbox/FR-345/S1` in `packages/lagrange_hosting/test/lagrange/hosting/gateway_unit_test.exs`.
  Verify: `gateway_unit_test.exs` 4/4 green.
  Fault-injection: packages/lagrange_hosting/priv/ansible/roles/sandbox_confinement/templates/ex-sandbox-gateway.service.j2 -- the line `Environment=EX_SANDBOX_WORKSPACE_HANDOFF=elsewhere` removed from the remote unit
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_unit_test.exs -- "sandbox/FR-345/S1 the remote gateway leaves the hand-off to the platform's, which keeps its own"
- [x] 3.2 `Lagrange.Hosting.Beam.WorkspaceProbe`, run from `Links.hello/2` before a remote gateway is ready; a failure marks it unavailable with `probe_failed` and closes its link (D4); oracle: `sandbox/FR-345/S2` in `packages/lagrange_hosting/test/lagrange/hosting/beam/links_test.exs`.
  Verify: `links_test.exs` 3/3 green.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/links.ex -- `hello/2` marking ready without the probe
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/links_test.exs -- `sandbox/FR-345/S2` red
- [x] 3.3 {no-behavior: host wiring, graded by its read-back asserts at converge} The gateway role exports with `root_squash,no_all_squash`, reads both back, and writes a file through the mount as the first subid whose owner it reads back on the platform host (D1, D4).
  Verify: ansible-lint clean; the read-back regex checked against `exportfs -s` lines. Not converged yet: 4.2.
- [x] 3.4 The probe reads a `:call` answer as the gateway sends it, an opaque `{:ok, result}`; it had read `File.cp`'s `{:ok, :ok}` as a failed copy and refused gw1 at its first readmit (2026-11-27, `{:copy, {:ok, :ok}}`), and 8ac941f2b, dropping the unwrap, refused it again (`{:copy, {:opaque, _}}`); oracle: `sandbox/FR-345` in `packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_probe_test.exs`, the probe against a client that runs the call in the workspace.
  Verify: `workspace_probe_test.exs` 1/1 green.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/workspace_probe.ex -- the old `{:ok, {:ok, "PROBE=1\n"}}` match
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_probe_test.exs -- red with `{:error, {:copy, {:ok, :ok}}}`, prod's error; 8ac941f2b's probe red too

## 4. Rollout

- [x] 4.1 {no-behavior: a deploy} Pin this Lagrange in the product and deploy the platform host, switching its gateway to 1.14.0. Verify: the platform gateway answers `:workspace`.
  Done 2026-11-27: Axonn 17a2cabb6 (Lagrange 922e19a16) cut over with the gateway at 1.14.0-5e1f5eb48a34; gw1's readmit probe passed its `:workspace` hand-off step on it.
- [x] 4.2 {no-behavior: a converge} Converge gw1 with tags `gateway_workspace`, `gateway_release`. Verify: the export and probe read-backs pass.
  Done 2026-11-27: `gateway.yml -l axonn-gw1,axonn-prod --tags gateway_link,gateway_account,gateway_workspace,gateway_release` (the release's unit needs the account's facts, the account the platform's launch key), 0 failed; every read-back ok. The probe's `cd` resolved through the logical `$PWD` under the 0700 mounts directory and failed for a uid that could write there; it now writes by relative path.
- [x] 4.3 {no-behavior: an operation} Readmit gw1. Verify: the workspace probe passes at its `hello`, and a sandbox on gw1 copies a file and reads its env file.
  Done 2026-11-27: on Axonn 831402b46 (Lagrange 9754744d5) `Admission.admit` moved gw1 from unavailable/probe_failed to available; its link is ready and the journal logged "the remote gateway 01a1fa83-8082-7971-8c0a-18dcbcd7e919 answered its link" at 17:53:16 UTC. The probe copied a file and read the env file in a gw1 sandbox.
