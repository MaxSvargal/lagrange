## 1. Values and site (deployment/FR-404)

- [x] 1.1 Write `deployment/FR-404/S4` first in `packages/lagrange_host/test/loop_serve_entry_test.exs` (the generate-once task rendered and run as in `loop_serve_test.exs` S2, with the fake `caddy`), then add `enter_link` and `enter_cookie` to the generate-once task of `roles/loop_host/tasks/serve_row.yml` (D1) and to its slurp list (D2); extend the expected output list of `deployment/FR-345/S2` with the two names; verify S4 and `test/loop_serve_test.exs`; oracle: deriving the cookie with the link's label fails S4 (the values must differ), and dropping the `-nt` rule fails the rotation half of S4.
  Verify: `mix test test/loop_serve_entry_test.exs test/loop_serve_test.exs` in `packages/lagrange_host`, 18 passed. The derived values are rewritten when their content differs from the derivation, not by mtime, so a rotation within one second still rotates them.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve_row.yml -- `derive enter_cookie cookie` replaced by `derive enter_cookie link`
  Caught-by: packages/lagrange_host/test/loop_serve_entry_test.exs -- "the token and cookie are made once and follow the password" (`enter_link != enter_cookie`)
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve_row.yml -- the content comparison in `derive` replaced by `[ -s "$d/$1" ] && return 0`
  Caught-by: packages/lagrange_host/test/loop_serve_entry_test.exs -- "the token and cookie are made once and follow the password" (the rotation run names no `enter_link`)
- [x] 1.2 Write `deployment/FR-404/S1` to `S3` first in `test/loop_serve_entry_test.exs` (render `serve-site.caddy.j2` through the `render.sh` harness with values T and C), then rewrite `templates/serve-site.caddy.j2` to the three `handle` blocks of D3; verify S1 to S3, `deployment/FR-345/S1` and `test/loop_serve_edge_test.exs`; oracle: a `basic_auth` block outside the last `handle` fails S1, and a cookie matcher without the anchors fails S2.
  Verify: `mix test test/loop_serve_entry_test.exs test/loop_serve_test.exs test/loop_serve_edge_test.exs` in `packages/lagrange_host`, 42 passed; S1 to S3 fail on the base template. The redirect is `redir * / 302`: a bare `redir / 302` would read `/` as a path matcher. `deployment/FR-345/S1` now renders with the two values the site needs.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-site.caddy.j2 -- a `basic_auth` block added at site level, ahead of the `handle` blocks
  Caught-by: packages/lagrange_host/test/loop_serve_entry_test.exs -- "every other request, a wrong token included, falls to basic auth"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-site.caddy.j2 -- `(^|;\s*)` and `(;|$)` removed from the cookie matcher
  Caught-by: packages/lagrange_host/test/loop_serve_entry_test.exs -- "the cookie with the row's value is proxied without basic auth, and no other value is"

## 2. The link (deployment/FR-404)

- [x] 2.1 Write `deployment/FR-404/S5` first in `test/lagrange_serve_script_test.exs` (the existing host fixture with `SERVE_DOMAIN` and an `enter_link` file; the sudoers template rendered for a row), then add `SERVE_DOMAIN` to `templates/serve.conf.j2` and the `--link ROW` form to `files/lagrange-serve` (D5); verify S5 and the FR-346 scenarios; oracle: accepting `lagrange-serve ROW --link` instead fails the sudoers half of S5.
  Verify: `mix test test/lagrange_serve_script_test.exs test/loop_serve_test.exs` in `packages/lagrange_host`, 24 passed. The test renders `serve.conf.j2` rather than the hand-written fixture. D5 assumed every row name is an account name; `LoopRows` checked only the serve account, so a serving row named `--link` (with `serve.user` set) passed. `LoopRows.check/5` now refuses a serving row whose name is no account name.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve -- the link form read as `lagrange-serve ROW --link` (`${2:-} = --link`, `row="$1"`)
  Caught-by: packages/lagrange_host/test/lagrange_serve_script_test.exs -- "root prints the row's entry link from the role's serve.conf and nothing else"
  Fault-injection: packages/lagrange_host/lib/lagrange_host/loop_rows.ex -- the row-name check (`serve_name_refusal/1`, then a clause of `serve_refusal/3`) removed
  Caught-by: packages/lagrange_host/test/lagrange_serve_script_test.exs -- "the loop owner's sudoers entry matches no --link invocation"
- [x] 2.2 Write `deployment/FR-404/S6` first in `test/host_serve_link_test.exs` (a loop-host ops root fixture and a recording runner), then add `Mix.Tasks.Host.ServeLink` (D6); verify S6; oracle: passing the row without the account check lets `x;y` reach the runner and fails S6.
  Verify: `mix test test/host_serve_link_test.exs` in `packages/lagrange_host`, 3 passed. The task also refuses a row the inventory does not serve, so the oracle drops both row checks; dropping the account check alone still stops `x;y` at the serving-row check. The slurp loop of 1.1 regained the space ansible-lint's `jinja[spacing]` asked for.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.serve_link.ex -- the account check (`Regex.match?(@account, row)`) and the serving-row check (`serving!/3`) removed
  Caught-by: packages/lagrange_host/test/host_serve_link_test.exs -- "a row that serves nothing, a bad name, a missing row or an unknown option connects nowhere"

## 3. Live check, docs and gates

- [x] 3.1 Extend the Molecule verify of the loop host: the entry path answers 302 with the cookie, `/` with the cookie answers 200 without credentials, a wrong token and a wrong cookie get 401, and a second converge is unchanged; run it once.
  Verify: `mix test test/host_loop_molecule_test.exs --include integration_docker` in `packages/lagrange_host`, 0 failures. The `loop_host` scenario alone (`:60`) passed on the Mac seat's Docker; `loop_host_adopt` was not rerun, since this change does not touch it. The verify step also checks the cookie attributes, a cookie behind another cookie, a cookie with a prefix (401), that the loop owner cannot run `--link`, and that `enter_link` is root 600. The scenario's idempotence step covers the second converge.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-site.caddy.j2 -- `Max-Age=2592000` replaced by `Max-Age=3600`
  Caught-by: packages/lagrange_host/priv/ansible/molecule/loop_host/verify.yml -- "The entry link opens the staging without credentials" (run by test/host_loop_molecule_test.exs, 0/1 passed)
- [x] 3.2 `packages/lagrange_host/usage-rules/hosts.md`: the entry link, `mix host.serve_link`, and rotation by removing `basic_auth`. {no-behavior: documentation}
- [x] 3.3 Run `mix precommit`, `openspec validate enter-a-served-site-by-link --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify that each exits 0. {no-behavior: gate runs}
- [ ] 3.4 Person task `person/001-open-the-staging-by-link.md`: converge the loop host from `dev-server-host`, run `mix host.serve_link resher`, open the link in the Claude desktop browser pane and confirm the staging opens. {no-behavior: a check on a real host} {tier: standard}
