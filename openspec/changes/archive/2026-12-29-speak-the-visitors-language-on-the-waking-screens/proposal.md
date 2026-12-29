## Why

Commit ee5c96952c translated the starting screen of a published site
into Russian, but left the snapshot banner, the "Unavailable" and the
"Not published yet" screens in English, added
`Lagrange.Hosting.Web.ColdStart.localized_url/2` with no caller, and
read a `__lagrange_locale` query parameter that then stays in the
visitor's URL after the site wakes
(the screens: `packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start.ex:487`, the banner: `packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start.ex:447`). The responses vary by
`Accept-Language` without saying so, and no test covers the Russian
screen. Operator 2026-11-29 (translated): "Apply the recommendations."

## What Changes

- Every screen the cold start serves (starting, unavailable, not
  published, and the banner on a saved copy) speaks the visitor's
  language from `Accept-Language`, English when none is supported.
- `localized_url/2` and the `__lagrange_locale` parameter go.
- Each of those responses carries `vary: accept-language`.

## Impact

`packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start.ex`, its
gettext catalog and tests. The published check keeps reading the English
titles: it sends no `Accept-Language`.
