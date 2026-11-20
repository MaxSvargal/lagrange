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

Groups are `:auth`, `:organizations` and `:invitations`; `take-the-organization-pages-into-the-product` later leaves `:auth` alone. Rejected: path-level exclusion, because a group is what a product decides on. A left-out group's code stays, and no route reaches it.

### D4. Enforcement

| Rule | Mechanism |
|---|---|
| Defaults unchanged | `FR-411/S3` compares the route table with a recorded one |
| Options reach pages | `FR-411/S1` |

### D5. `layouts:` gives the identity forms pages of their own

The plan assumed a sign-in page to wrap. The platform has none: `/sign-in`, `/register` and `/reset` redirect to `/?identity=`, drawn by the product's home panel, and Reelsberry's home draws none. A layout on a redirect would have satisfied nothing. So with `layouts:` the three paths mount `sign_in_route`, whose LiveView takes the `auth` layout and the overrides. Without it the table is today's (`FR-411/S3`).

### D6. The route table says where the door is

`LagrangeWeb.Auth.Door` answers from `Phoenix.Router.route_info`: a LiveView at `/sign-in` is a page, anything else is the panel. The controllers, the throttle, `RequireUser` and `LiveUserAuth` ask it, including on routes `lagrange_routes/1` did not mount. Rejected: a `private:` flag on the auth scope, which `RequireUser` on a product's route cannot see, and a generated router function, which is a second record of what the table says. A refusal under a page uses the plain `:error` flash, and a registration waiting on its link gets an `:info` flash at `/sign-in`, since the session key that the panel reads has no reader there.

### D7. `auth_overrides:` replaces the kit's set

The kit's `LagrangeWeb.AuthOverrides` restyles onto Axonn's tokens, which a product with its own kit does not have. The library's defaults stay last, as every override list ends. So a product overriding nothing about the banner keeps the library's banner.

### D8. S1 is graded in the admin kit

A real sign-in needs a database, and `lagrange_web_kit`'s suite starts none. `lagrange_admin_kit` depends on the web kit and has the repo and the sign-in generators, so S1 runs there on a product router and endpoint of its own. S2 and S3 stay in the web kit.

### D9. `shell_pipelines()` defaults `otp_app`, arity 1 stays

`Lagrange.Accounts.User` lives in the kernel, so the app is `:lagrange_kernel` for every product. `otp_app:` is still accepted, because a router that passes it loses nothing and this change owes Axonn no edit. The installer accepts both arities.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `lagrange_routes/1` | Extended. |
| AshAuthentication's overrides | Adopted. |
| `LagrangeWeb.AuthOverrides` | The default set. The plan named `Lagrange.Product.AuthOverrides` and an `identity.name` feed; neither exists. |
| Reelsberry's `:site` pipeline | Kept for its own pages. |

## Risks / Trade-offs

- [A product leaves out a group another page links to] → a 404 in dev shows it. `Lagrange.Product.Wiring` reads a checkout's knowledge and sees no links, so it reports nothing here. `LagrangeWeb.Live.MembershipHook` redirects a lapsed membership to `/organizations`, so a product on the `:tenant` hooks that leaves that group out answers a lapsed member with a 404.
- [Layout mismatch with kit components] → Reelsberry's kit supplies the flash and form bits its layout needs, and task 2.1 checks them in a browser.

## Migration Plan

Lagrange first, with defaults. Then Reelsberry takes the pin. Rollback is the previous pin.

## Open Questions

None that change what gets built.
