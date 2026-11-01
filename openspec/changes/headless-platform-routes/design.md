## Context

`web-shell/FR-410` holds one router call. `lagrange_routes/1` takes only `product:` (`router.ex:75`), with the layout at `router.ex:38,114,125`. AshAuthentication's overrides already exist as the seam for auth pages. Reelsberry owns its daisyUI kit, by the product decision taken for its UI.

## Goals / Non-Goals

**Goals:** Reelsberry's pages all look like Reelsberry.

**Non-Goals:** a headless component library.

## Decisions

### D1. Options on the existing call

Options keep `FR-410`'s one call. Rejected: a product copying routes by hand, since those are what the macro exists to avoid.

### D2. Layouts are passed, not configured

The option is at compile time in the router, where a reader looks for it. Rejected: a config key, which would grow the connection this set is shrinking.

### D3. `except:` by group

Groups are `:auth`, `:organizations` and `:invitations`. Rejected: path-level exclusion, because a group is what a product decides on. A left-out group's code stays, and no route reaches it.

### D4. Enforcement

| Rule | Mechanism |
|---|---|
| Defaults unchanged | `FR-411/S3` compares the route table with a recorded one |
| Options reach pages | `FR-411/S1` |

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `lagrange_routes/1` | Extended. |
| AshAuthentication's overrides | Adopted. |
| `Lagrange.Product.AuthOverrides` | Adopted as the default set, and `identity.name` feeds it. |
| Reelsberry's `:site` pipeline | Kept for its own pages. |

## Risks / Trade-offs

- [A product leaves out a group another page links to] → `Wiring` reports a link to a left-out group where it can see one. Otherwise, a 404 in dev shows it.
- [Layout mismatch with kit components] → Reelsberry's kit supplies the flash and form bits its layout needs, and task 2.1 checks them in a browser.

## Migration Plan

Lagrange first, with defaults. Then Reelsberry takes the pin. Rollback is the previous pin.

## Open Questions

None that change what gets built.
