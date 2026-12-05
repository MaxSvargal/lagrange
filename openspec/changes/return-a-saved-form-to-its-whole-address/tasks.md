## 1. Return to the whole address

- [x] 1.1 Write `platform/FR-239/S1` to `S3` first in `packages/lagrange_gen/test/lagrange_gen/page_render_test.exs` over a rendered plain and live fixture application; S1 is red where the redirect drops the query. Then add `_return` to `hidden(:site)` and `@carried`, assign `return_to` in `page/2` by design D1, and read it in `back_to/1` by D2. Regenerate the plain goldens. Verify S1 to S3 and the goldens. Oracle: the `location` header of each response equals the submitting address in S1 and the form's page in S3.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/page_controller.ex -- the guard accepts any string starting with `/`, and then S3's `//elsewhere.example/` is followed
  Caught-by: packages/lagrange_gen/test/lagrange_gen/page_render_test.exs -- S3 fails on the redirect to `//elsewhere.example/`

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-239` is still this change's, renumbering spec, contract and tasks if another change took it. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate return-a-saved-form-to-its-whole-address --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
