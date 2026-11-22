## Context

The pins and sources read for this change:

- Lagrange main `8170318af`;
- Axonn `3c750c545`, pinned to Lagrange `9233b445d`;
- Reelsberry `9cc7d92`.

`let-extensions-contribute-routes-and-setup` is in progress. Its tasks 1–4 are done (callbacks, kit and hosting extensions, plugs, routes, setup, operator commands, the mailer check, the `.env` loader and the config rows). Its tasks 5.x, 6.1 and 7.1 are open. Task 7.1, the Axonn adoption, cannot land as written. Axonn's section leaves the kits out, and listing them collides with the children Axonn starts.

## Goals / Non-Goals

**Goals:**

- A product author who lists a kit learns, before booting, which hand-started children to delete.
- The last kernel operator function a product wraps becomes a command.

**Non-Goals:** see proposal.

## Decisions

### D1. The kits stay `default:`, and the products list them

A kit runs when the product lists it, or when the product has no section.

- **Rejected: move both kits to `always:`.** That mounts `/api/v1` in every product that installs the web kit, including Reelsberry, which serves no v1 API today. A pin bump would then add a public, token-authenticated surface that nobody chose. It also leaves no way to opt out short of removing the dependency.
- **Rejected: an additive section, where defaults run unless left out.** That changes `platform/FR-072` for billing, storage and model access in every product.

### D2. Report the duplicate and its extension; do not rewrite

`Lagrange.Product.Shape.children/1` already walks each `Application` children list (`platform/FR-093`). It gains one comparison: the child's module against the modules the installed packages' `default:` and `always:` extensions return from `children([])`. A match reports `<App> starts <Child>, which <Extension> starts when the product lists it`. When the section already lists the extension, the finding adds that the boot will stop on a duplicate start.

- **Rejected: rewriting the children list through Igniter.** Children lists are hand-ordered and commented, and the upgrade cannot tell a deliberate copy from a stale one.
- **Rejected: a boot-time check.** The product's web application starts after `Lagrange.Platform`, so the platform cannot see its children before the crash.

`children([])` runs with no options and with the configuration the mix task loaded. An extension whose child list depends on runtime config is therefore matched on the children it returns in that environment. For the web kit, `InternalEndpoint` appears only when its port is configured, which `config/dev.exs` sets in both products.

### D3. A departure does not silence a contributed child

A recorded departure says why the product keeps a child the standard shape lacks. When an installed extension contributes the same child, that reason cannot hold. The extension starts it once the product lists the extension, and leaving the extension out under `leaves_out` removes the contribution. So the departure is ignored for a contributed child unless the section names that extension under `leaves_out`. The finding is a warning in the upgrade output, as every shape finding is. Nothing refuses.

### D4. The backfill is a kernel operator command

`operators.backfill_studio_accounts` maps to `{Lagrange.Operators.Commands, :backfill_studio_accounts}` with the summary "gives each operator without a studio account one in the house tenant". It joins the existing rows in `Lagrange.Platform.Kernel.operator_commands/0` and needs no new code path.

### D5. Enforcement

- `platform/FR-322` is tested over fixture products in `wiring_test.exs`. Its enforcement is the wiring findings, which `mix lagrange_kernel.upgrade` prints.
- `platform/FR-323` is tested through `mix lagrange.op` in `operator_commands_test.exs`.
- Both scenarios are in `proposed/contract.yaml`.

### D6. `AxonnWeb.EdgeBridge` stays in Axonn (decided 2026-11-21)

Decided 2026-11-21 by the orchestrator under the operator's standing best-practice instruction: option (a). The bridge restarts `ops/dev/caddy-admin-bridge.sh`, a script in Axonn's own tree, and Axonn is the only product that runs hosting behind a development Caddy. Moving it into `lagrange_hosting` would ship a product script as framework code with one consumer. Rejected: (b) move it with the script into `lagrange_hosting`'s dev tooling. A second product that runs hosting behind a development Caddy reopens this as its own change.

### D7. Reelsberry lists the web kit and serves `/api/v1` (decided 2026-11-21)

Decided 2026-11-21 by the orchestrator under the operator's standing best-practice instruction: option (a). One list line replaces two hand-started children, and the JSON API answers only to bearer tokens, which Reelsberry issues to nobody until it chooses to. Nothing becomes reachable without a token. Rejected: (b) name the kit under `leaves_out` and keep the two children with departures. That keeps the duplicated wiring this change removes.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Lagrange.Product.Shape.children/1` | Extended: the same walk, plus one comparison |
| `Lagrange.Platform.Config.installed_extensions/1` | Reused to list the `default:` and `always:` extensions |
| `Lagrange.Extension.get/2` with `:children` | Reused to read each extension's children |
| `left_out_defaults/0` boot warning (`platform/FR-072/S12`) | Kept as is; it covers a left-out kit whose children nobody starts |
| `Lagrange.Platform.Kernel.operator_commands/0` | Extended by one row |
| `AxonnWeb.EdgeBridge` | Not moved: one consumer, product script (D6) |

## Risks / Trade-offs

- [A product takes the pin, lists a kit, and keeps one hand-started child] → The boot stops on a duplicate start. The adoption tasks list the kit and delete the children in one commit, and the finding names every child to delete.
- [`children([])` raises for an extension that needs options] → The comparison rescues and skips that extension, and logs its name in the finding list as unread.
- [Reelsberry gains `/api/v1` by listing the web kit] → The JSON API comes with the kit. D7 decides that Reelsberry serves it, behind bearer tokens it issues to nobody yet. A product that wants no v1 API names the kit under `leaves_out` and keeps its two children with departures. That is exactly the escape hatch.

## Migration Plan

1. Land the finding and the command row, then bump the pin in each product.
2. Run `mix lagrange_kernel.upgrade` in each product, which prints the contributed-child findings.
3. In one commit per product, list the kits, then delete the children and the departures the findings name.
4. Rollback: revert the product commit. The framework part changes only a report and one command row.

## Open Questions

None.
