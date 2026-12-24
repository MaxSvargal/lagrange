## 1. The catalogue and the error

- [ ] 1.1 Write `platform/FR-261/S1` and `platform/FR-261/S2` first in `packages/lagrange_resource/test/lagrange/action_refusal_test.exs`; red while no module exists. Then add `Lagrange.ActionRefusal` (the `refusal` macro, `codes/1`, `error/3`) and `Lagrange.ActionRefusal.Error` as an Ash invalid-class exception. Verify S1, S2. {tokens: 45000} {tier: standard}
  Fault-injection: packages/lagrange_resource/lib/lagrange/action_refusal.ex -- build the error without its `field`
  Caught-by: packages/lagrange_resource/test/lagrange/action_refusal_test.exs -- the error holds the field `:quantity`

## 2. The code check

- [ ] 2.1 Write `platform/FR-262/S1` and `platform/FR-262/S2` first in `packages/lagrange_resource/test/lagrange/action_refusal_code_test.exs`; red while any code is accepted. Then make `error/3` a macro that checks a literal code at compile and a function clause that raises for a computed one. Verify S1, S2. {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_resource/lib/lagrange/action_refusal.ex -- accept a literal code the catalogue does not declare
  Caught-by: packages/lagrange_resource/test/lagrange/action_refusal_code_test.exs -- a misspelt literal fails the build

## 3. The text

- [ ] 3.1 Write `platform/FR-263/S1` and `platform/FR-263/S2` first in `packages/lagrange_resource/test/lagrange/action_refusal_text_test.exs` over a test gettext backend; red while no translate function exists. Then add `Lagrange.ActionRefusal.translate/2` using the catalogue's domain and the viewer's locale, falling back to the English id with the values filled in. Verify S1, S2. {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_resource/lib/lagrange/action_refusal.ex -- return an empty string when the locale has no translation
  Caught-by: packages/lagrange_resource/test/lagrange/action_refusal_text_test.exs -- a locale with no translation shows the English text

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate give-action-refusals-codes-from-one-catalogue --strict`; run `mix gatehouse.openspec.check`. {tokens: 15000}
