## 1. Tenant screens

- [ ] 1.1 Write `packages/lagrange_web_kit/test/lagrange_web/screen_tenant_test.exs` first for `web-shell/FR-418/S1` and `S2`. Verify red: the fixture screen does not compile.
- [ ] 1.2 Pass the session's tenant by D1. Verify 1.1. Oracle: passing the tenant on reads only passes S1 and fails S2 with a nil `tenant_id`.

## 2. Admin base

- [ ] 2.1 Write `packages/lagrange_admin_kit/test/lagrange_admin_web/live_resource_screen_test.exs` for `admin-console/FR-062/S1` and `S2` first. Verify S2 red.
- [ ] 2.2 Add `refuse:` to the screen and rebuild the admin base on it by D3. Verify 2.1 and the admin kit's suite.

## 3. Generator

- [ ] 3.1 Write `packages/lagrange_gen/test/mix/tasks/gen_entity_screen_test.exs` for `web-shell/FR-419/S1` first. Verify red.
- [ ] 3.2 Make the generators write screens by D2. First move `boards/1`, `views/1` and `linked/2` (`record_pages.ex:20-23,87`) with their tests to `LagrangeGen.Screens`, add the upgrader rename of `LagrangeGen.RecordPages.linked/2`, and verify the moved tests and the upgrader test; then delete `RecordPages` with its templates and remaining tests. Verify 3.1 and record generator `lib` lines as `MEASURED`.
- [ ] 3.3 Run `mix precommit`, `mix openspec.check` and `openspec validate draw-every-record-page-as-a-screen --strict`.
