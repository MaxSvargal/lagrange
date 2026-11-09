## Context

- `LagrangeGen.PageController.source/1` writes `page/2`, `refill/1`,
  `submitted/3` and `back_to/1`. Both outcomes of `submitted/3`
  redirect to `back_to(params)`.
- `LagrangeGen.Forms.hidden(:site)` writes `_csrf_token` and `_page`
  with `value={@page}`.
- `LagrangeGen.Lists` keeps a list's search, sort and page in the query.
- `LagrangeGen.Operations` ignores carried inputs listed in `@carried`.

## Decisions

### D1. The address is assigned once per request

`page/2` assigns `return_to` from `Phoenix.Controller.current_path(conn)`,
which holds the path and the query. The form's hidden `_return` reads
`@return_to`, so no template computes it.

### D2. The controller accepts only its own pages

`back_to/1` takes `params["_return"]` when it is a binary starting with
`/` and not `//`, and its path part (before `?`) is a value of `@paths`
or a record page path; otherwise it returns what it returns today. A
refused submission keeps its flash across the redirect, as now.

## Reuse record

- `Phoenix.Controller.current_path/1` for the address.
- `back_to/1` and `record_page/1` in the generated controller: extended.
- `@carried` in the generated dispatcher: one more name.
- Considered and not used: `Plug.Conn` referer header. Browsers may
  strip it, and it is not the form's own record of where it was.

## Enforcement

- `platform/FR-239`:
  `packages/lagrange_gen/test/lagrange_gen/page_render_test.exs`, which
  renders generated pages; S1 posts through the generated controller of a
  rendered fixture application, S2 drives the live page with
  `Phoenix.LiveViewTest`.

## Risks / Trade-offs

- [Golden churn] every plain page golden gains one hidden input.

## Migration Plan

D1 and D2 in one task; `mix lagrange.upgrade` does not rewrite existing
forms, which keep falling back.

## Open Questions

None.
