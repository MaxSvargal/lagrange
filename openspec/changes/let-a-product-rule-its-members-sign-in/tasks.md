## 1. Declaration

- [ ] 1.1 Add the `sign_in` section (`methods`, `registration`, `policy`) to `Lagrange.Product.Dsl`, with defaults equal to today and a verifier that `policy` implements the behaviour; verify `accounts/FR-059/S2`; oracle: a product with no section passes every existing accounts test.
- [ ] 1.2 Leave unlisted methods' routes out of the router and refuse their actions; verify `accounts/FR-059/S1` and `S3`; oracle: listing only `:password` makes the passkey route answer as an unknown path.

## 2. Policy

- [ ] 2.1 Add the sign-in policy behaviour (`admit/2`, `judge_password/2`, `idle_after/1`, `record/1`) and ask `admit/2` in `Lagrange.Accounts.Binding.bind/2`, skipping the operator bypass; verify `accounts/FR-060/S1` and `S2`.
- [ ] 2.2 End sessions bound to an organization the policy refuses, through the `accounts/FR-053` path; verify `accounts/FR-060/S3`.
- [ ] 2.3 Judge new passwords per organization on registration, reset and change; verify `accounts/FR-061/S1`; oracle: the old password still signs in after a refusal.

## 3. Sessions

- [ ] 3.1 Record the person's last request on the session and end it past `idle_after/1` in the session plug and LiveView mount; verify `accounts/FR-062/S1` and `S2`; oracle: a heartbeat-only LiveView ends after the limit.
- [ ] 3.2 Emit `[:lagrange, :accounts, :binding, :ended]` with its reason and call `record/1` after each binding event, logging failures; verify `accounts/FR-063/S1` and `S2`.

## 4. Account rules a product relies on

- [ ] 4.1 Key the existing single refusal (`LagrangeWeb.Auth.Refusal.incorrect/0`) with a test that compares the unknown-address and wrong-password answers; verify `accounts/FR-064/S1`; oracle: a refusal that names the unknown address fails the test.
- [ ] 4.2 Make `change_password` end the person's other sessions and keep the caller's, instead of `log_out_everywhere`; verify `accounts/FR-065/S1` and `S2`; oracle: today's action, which ends the caller's session too, fails S1.
- [ ] 4.3 Record address, device and last request on each bound session; add the list and end actions scoped to the organization, with the access model deciding who manages; close the ended session's live pages through the `accounts/FR-053` path; verify `accounts/FR-066/S1`..`S3`; oracle: a list filtered by person instead of by binding shows P's O2 session and fails S3.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `openspec validate let-a-product-rule-its-members-sign-in --strict`.
