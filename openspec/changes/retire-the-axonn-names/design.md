## Context

After `own-names-by-their-reader`, `git grep -i axonn -- packages ops`
returned about 3,800 lines. Of these, 266 files are resource snapshots
(`"repo": "Elixir.Axonn.Repo"`, persisted). The host role trees hold 2,038
lines, mostly `axonn_*` variables and registers. The rest are host scripts,
`services.env`, test configs, fixtures and docs. The only real host is
axonn's production host (`lagrange_product: axonn`). Reelsberry's inventory
names a documentation address (192.0.2.10).

## Decisions

- **Host role variables are renamed by prefix: `axonn_<x>` → `lagrange_<x>`.**
  The one collision is the product-set `axonn_slot_table`. It becomes
  `lagrange_default_slot_table`, because `lagrange_slot_table` already
  names the per-product table derived from it.
- **The generated playbook maps the old inventory names.**
  `roles/base/tasks/old_names.yml` runs first in `pre_tasks` with
  `tags: [always]`. For each `axonn_<x>` in the host's variables whose new
  name is unset, it sets the new name and prints one deprecation line
  naming the new keys and `mix lagrange.upgrade`. A role default does not
  appear in `hostvars`, so only inventory values are mapped. An old
  inventory value that templates a renamed role default fails with
  Ansible's undefined-variable error, right below that line.
  Alternative: dual defaults in every role. Rejected: 545 lines, and they
  read wrong after the window.
- **Product-owned host names derive from `lagrange_product`; host-wide
  ones take `lagrange-*`.** Every unit, slice, account, path or health
  check slug that holds a product's data or runs its service is
  `{{ lagrange_product }}…`. On axonn's host every derived name equals
  today's, so the converge changes nothing there. Stateless host-wide
  files (sysctl, tmpfiles, nft and the launch scripts) take `lagrange-*`.
  The role removes the old file, and links an old script name for the
  window the way `lagrange-as` did.
- **Env fallback by reader world.**
  - Shell: `priv/bin/old-names.sh`, sourced by each script, exports
    `LAGRANGE_<n>` from `AXONN_<n>` for each listed `<n>`, with one stderr
    line.
  - Elixir tooling: `LagrangeTestKit.Env.renamed/2`.
  - Packages' test configs: `System.get_env("LAGRANGE_X") || System.get_env("AXONN_X")`.
  - Each list or call names `2026-12-31`, and the gate's allowlist points
    at these files as the dated fallback table.
  - A setter (`release.sh build`, `mix_build/3`) sets both names.
- **`services.env` keys become `LAGRANGE_*`.** Its readers match
  `(?:LAGRANGE|AXONN)_`: `ops/lib/starter.ex`, the test kit's image pin,
  the Ansible pin parse and `mix services.outdated`. The Compose file reads
  `docker/.env`, which the test kit writes under both names.
- **The upgrade step lives in `lagrange_kernel.upgrade`.** It is keyed to
  the commit that renames, because every product depends on the kernel.
  It rewrites text files: `services.env`, `ops/ansible/**/*.yml`,
  `ops/host/*.env`, the root `mix.exs` and `ops/caddy/Caddyfile`. Only
  framework-owned names are rewritten (`axonn_<x>` variables,
  `AXONN_<pin>`, the host script variables, `AXONN_RELEASE_COMMIT`).
  Frozen names stay (`AXONN_DB_*`, `AXONN_AI_*`). It is idempotent, so a
  product that already holds the names sees no change.
- **Gate: a source rule with an allowlist.** `Ops.Gates.SourceRules.OldNames`
  runs inside the existing blocking `source_rules` step. It reads
  `ops/baselines/old_names.tsv`, with `glob<TAB>regex<TAB>reason` per row,
  and reports each `axonn` line under `packages/` or `ops/` that no row
  covers. CHANGELOGs and the allowlist itself are excluded. The report-only
  `package_surface` old-name count is retired with its ceilings, since the
  new rule supersedes it.
  Alternative: a new gate step. Rejected: `source_rules` already runs on
  these paths and reports file:line.
- **Frozen names stay, with their reasons in the allowlist.**
  - *Generated-app contract:* deployed apps read it.
  - *Persisted:* migrations, snapshots, `.axonn/`, `.axonn-*.env`,
    `refs/axonn/*`, tags in repositories, `data-axonn-*` in stored designs,
    and the `_axonn-*` DNS labels.
  - *Cross-boundary:* cookies, the `x-axonn-*` headers, `axonn:*` JS
    events, the `mcp__axonn__` tool names, and Stripe metadata.
  - *Copyright:* the LICENSE files.
  - *Window fallbacks:* the reads and lists above.

## Risks

- A product that bumps the pin by hand keeps its old names until
  2026-12-31, then breaks. Mitigation: the deprecation line on every
  converge and test run, and the gate's dated rows.
- A host-wide rename that drops an old file can leave a duplicate if a
  task misses the removal. The `names` molecule scenario seeds the old
  files and checks a second converge reports `changed=0`.
