## Context

The rule from `own-names-by-their-reader` is that a name takes the prefix of
the code that owns or reads it. `retire-the-axonn-names` applied it to
framework-owned names and froze what could break. The frozen list is what this
change reopens, so each name below was re-read at `fd22ebde` rather than taken
from the sweep.

**Who sees a name.** A *person* sees a rendered page, an email, a DNS
instruction, a URL or a cookie name. A *model* sees prompts, tool names and
workspace files. An *operator* sees env names, units, paths, containers,
cgroups, process names, log lines and errors. Nobody sees a module attribute,
an ETS name, an internal context key, a telemetry handler id or a stored row.

## Decisions

### D1. A slug derived from the declaration, not a new option

`Lagrange.Config.product_slug/0` is `product_name/0` (`platform/FR-069`, the
declared `identity.name` unless `product_name:` overrides it) lowercased, keeping
letters and digits, and `lagrange` when no product is configured or the name
leaves nothing. Main settled the letters-and-digits form while this change was in
work (D12); the fallback stays because a DNS label or a cookie cannot be empty. A separate declared option would give Axonn and
Reelsberry one more line to get wrong; the derivation gives Axonn `axonn` and
Reelsberry `reelsberry`, and `lagrange_product` on their hosts already holds
those values.

Axonn's values stay byte-identical, so its DNS records, cookies, recordings and
host paths do not move. That is why these take the slug and not a neutral name.

Alternative rejected: one neutral name (`mcp__lagrange__`, `_lagrange-join`) for
every product. It would ask every domain owner to republish a TXT record and
rotate Axonn's recorded request keys for no reader's benefit.

### D2. Old values read beside new, in the reader

Each stored value keeps its old form readable at its one read site. There is no
migration task, because the old form is only ever found, never enumerated.

### D3. The window date is one date

Host and tooling names read their old form until 2026-12-31, the date of the
earlier sweep, so one removal sweeps both. A name held by data that outlives a
deploy (a generated app's source, a stored event, an old commit) has no date:
it is read for as long as such data exists, and its row says `persisted`.

### D4. The serving path moves through Caddy's existing guard

Caddy's active check names one URI. On a converge with an old slot running, the
reload guard in `roles/platform/tasks/caddy.yml` already asks whether a slot
answers the check before reloading and otherwise keeps the loaded configuration
for the first slot deploy to reload. The guard therefore asks the new path, so
an old slot simply postpones the reload to the deploy that makes it safe. The
plug answers both paths until the window closes, so a product Caddyfile that
still says `/_axonn/serving` keeps working.

The product's own Caddyfile is the product's: `mix lagrange.upgrade` does not
rewrite its `health_uri`. An instant rollback to a slot on the older pin would
fail a check on the new path, so the note tells the product to change it in a
deploy after the first one on this pin.

### D5. Generated apps are written to both ways

A generated app holds its variable names in its own source and outlives any
window. The generator emits the new names; the platform writes both names into
the env files; `Credentials.reads_credential?/1` matches either. The env files
move to `.lagrange-*.env`, the old file is written with the same text so a
release on an older pin still sources its credential, and the
old names stay in `@secrets` and `@platform_exclude` because old workspaces and
old commits hold them.

`Credentials.secret_key_base/1` keeps its HMAC label: it is an input to a
derived value, not a name anyone sees, and changing it would rotate every
sandbox's sessions.

### D6. The schema alias is a symlink

Probed against OpenSpec 1.11: with `schemas/axonn -> lagrange`, a change saying
`schema: axonn` resolves. So the directories move to `lagrange` and
`lagrange-minimal`, the old names are symlinks, a product's `schema: axonn` keeps
working, and archives stay as written.

### D7. The billing default goes, and is not replaced

A default file is the defect: any product that runs the seed gets someone else's
prices. `seed_plans/0` reads `config :lagrange_billing, :plans_path` (a path or
`{app, relative_path}`, since a release has no source tree) and returns an error
naming the key when unset. `priv/billing/plans.sample.yaml` is a neutral starting
point and never a default (D12). No upgrade step guesses a price list.

### D8. The gate is the definition of done

The predicate is `git grep -il axonn` outside archives and CHANGELOGs is covered
by a reasoned row, and no row covers nothing. Encoding it means a later name
cannot drift back, and a renamed value cannot leave a dead row that would excuse
a new one. Reasons say why a name stays, using the audience above.

### D9. Names

`S` is the slug (D1), `N` a neutral platform name with the old value read until
2026-12-31 (D3), `P` a neutral name with the old value read while data holds it.

| Name | Seen by | Becomes | Kind | Old value |
|---|---|---|---|---|
| `fragment.language.md` "reads Axonn" | model | `{{ product }}`, the declared name | S | none: Axonn renders the same text |
| `mcp__axonn__`, MCP server `axonn` | model | `mcp__<slug>__`, server `<slug>` | S | `narration?/1` accepts the old name, stored in events |
| `_axonn-join` | person | `_<slug>-join` | S | verifier tries the new label, then the old |
| `_axonn-challenge` | person | `_<slug>-challenge` | S | same |
| `_axonn_passkey` | person | `_<slug>_passkey` | S | read both, 15-minute life |
| `_axonn_known` | person | `_<slug>_known` | S | read both, a year's life |
| `axonn/model_access` cgroup default | operator | `<slug>/model_access` | S | delegated per product |
| `axonn-sandbox.slice`, `axonn.slice` defaults | operator | `<slug>-sandbox.slice` | S | matches `deployment/FR-093` |
| `/var/lib/axonn/drift.json` default | operator | `/var/lib/<slug>/drift.json` | S | matches `lagrange_drift_summary` |
| `seed_plans/0` default, `plans.yaml` | operator, buyer | `plans_path` config, `plans.sample.yaml` | declared | fails naming the key (D7) |
| Ameriabank `axonn-` holder prefix | bank portal | `holder-` | P | a saved card's holder is stored per method, never recomputed |
| `/_axonn/serving` | person, operator | `/_lagrange/serving` | N | plug answers both (D4) |
| `AXONN_DB_SUPERUSER`, `_SUPERPASS`, `_AUTOSTART`, `_HOST`, `_PORT` | operator | `LAGRANGE_DB_*` | N | read second |
| starter's `AXONN_DB_HOST` | operator | `LAGRANGE_DB_HOST` | N | read second |
| `axonn-test-pg`, `axonn.test.*` labels | operator | `lagrange-*` | N | old labels still reaped |
| `organization: "axonn"` (4 `mix.exs`) | nobody at run time | the else-branch goes | removed | see D10 |
| `AXONN_DB_*` generated-app | model, operator | `LAGRANGE_DB_*` | P | both written (D5) |
| `AXONN_AI_TOKEN`, `AXONN_AI_GATEWAY` | model, operator | `LAGRANGE_AI_*` | P | both written; `lagrange_ai` reads new then old |
| `AXONN_SECRET_KEY_BASE` | model, operator | `LAGRANGE_*` | P | both written |
| `AXONN_PREVIEW_FRAME_ANCESTORS` | model, operator | `LAGRANGE_*` | P | both written: hosting writes it since `a619f74d`, the generator emits the new name, an old application reads its own |
| `axonn-slot=` process tag, `axonn-app.log`, `.axonn-boot`, `.axonn-deps-*` | model, operator | `lagrange-*` | P | a running server keeps its tag and log: both matched, log read second; a missing mark costs one reboot check or `deps.get` |
| `.axonn-db.env`, `.axonn-app.env` | model | `.lagrange-*.env` | P | both written; old sourced if new absent |
| `refs/axonn/generated`, `refs/axonn/attempts/*` | model | `refs/lagrange/*` | P | old generated read as fallback; old attempts stay and are never read |
| `.git/axonn-build` | operator | `.git/lagrange-build` | scratch | none |
| `.axonn/plan.json` | model | `.lagrange/plan.json` | P | read second; generated code holding it keeps it |
| `.axonn/renders/`, `.axonn/scaffold.json` | model | `.lagrange/*` | P | both excluded |
| `axonn.yaml` | model, person | `lagrange.yaml` | P | both read; an entry only the old file declares still counts |
| `agents.axonn.local`, `platform@axonn.local` | model, person | `agents.<slug>.local`, `platform@<slug>.local` | S | history stays; origin trailer is what is read |
| Stripe metadata `axonn_project` | person | `lagrange_project` | P | read both |
| `axonn-reference` robots agent | third-party site | `lagrange-reference`, `:robots_agent` overrides | N/A | no stored reader |
| `axonn`, `axonn-minimal` schemas | operator | `lagrange`, `lagrange-minimal` | N | symlink (D6) |
| `Axonn.Release.probe_sandbox()` in the probe unit | operator | `{{ lagrange_release_module }}.probe_sandbox()` | S | none: Axonn renders the same line |
| `axonn-template-recorder`, capture workspaces | operator | `lagrange-*` | scratch | none |
| Caddy ids `axonn-routes`, `axonn-route-*`, `X-Axonn-Upstream-Failed` | operator | stay | row | running hosts hold them; they fall with the web-kit plumbing change |

The remaining `AXONN_*` knobs and process names follow the N row, each in
`tasks.md`. Anything else is a row in `ops/baselines/old_names.tsv` with its
reason.

### D10. The Hex organization branch goes

`organization: "axonn"` sits in an `else` taken only when a sibling package is
absent. Every consumer reads these packages by git ref or by `vendor/` path, so
the sibling is present, or the dependency is `optional` and a parent never
fetches it. Nothing publishes them: no task or workflow runs `hex.publish`. The
branch is deleted rather than pointed at an organization that does not exist.
`LagrangeGen.upgrade` still repoints an old application named by registry
version; its fixture keeps the old organization.

### D11. Citations that dangle

The real count is over 600 lines (`design/`, `studio/`, `axonn-deployment/`,
`axonn-admin/`), not 267: the sweep's pattern missed `(`-less forms. The `axonn-*`
ones say `axonn` and fall now, and a runtime error must not cite a spec no reader
has. The `design/` and `studio/` ones name specs that stayed with Axonn, so a
reader in this repository cannot follow them. `@tag subject:` and `# guards:` in
tests are what the traceability gate reads for local ids only, so these are
comments. `dangling_citations.py` drops them in their own commit and can be rerun
if that commit conflicts. Its parentheses and leading references go without a
rewrite. A sentence that leans on the id ("which `studio/FR-039` forbids") keeps
it until the file next changes, since rewriting it needs the spec it cites, and
the web kit's are being moved by a sibling change. Illustrative ids in
`gatehouse_openspec`'s tests stay, as do living specs, migrations and test
fixtures, since a fixture can be a frozen copy of generated code that an upgrade
matches by its hash.
`dangling-citations.tsv` lists every citation and its decision.

### D12. Main's parallel renames stand

While this change was in work, main took `1a0dd09e`, `f65bddc7`, `be59a697`,
`1db51dd9`, `f9795e38`, `2fc94b5e` and `81be3d62`, which rename a subset of the
same values. They are already on main and a product can already read them, so
where both made the same call main's form stands: `product_slug/0` without
hyphens, `:plans_path` and `plans.sample.yaml`, `agents.<slug>.local` for the
storage author, `:robots_agent`, the preflight's own read of `AXONN_DB_AUTOSTART`.
This change keeps what main does not have, which is every other row in D9, the
gate and the citations. Main's `a619f74d` also made hosting write the frame
ancestors under the old name, so hosting writes both names per D5.

## Risks / Trade-offs

- A product renames its `identity.name` and its slug moves with it. Mitigation:
  a rename is already a migration of its host names; `UPGRADING.md` states it.
- A slot on an old release is marked unhealthy if Caddy reloads onto the new path
  before it drains. Mitigation: D4's guard, and `release.sh` reloading only after
  the new slot answers.
- A Reelsberry visitor's `_axonn_known` is read once and rewritten under the new
  name. No session is lost.
- Sibling sessions edit the web kit. The citation commit stands alone so it can
  be dropped and rerun from its script if it conflicts.

### D13. What the review of this change moved

A reviewer on another model read the finished tree against these notes, and five
of its findings were true.

The env files were removed on write, while an older pin sources `.axonn-db.env`
unconditionally, so a rollback would not boot. The platform now writes both.

`lagrange_hosting` required three `AXONN_*` lines in every hosted product's env
file though no package reads them, so a host saw the old name and a second product
had to set flags that do nothing. The requirement is gone. A product whose config
reads them can declare the check under `vars` in its own `roles.exs`, which the
derived playbook already merges. `deployment/FR-098/S2` changes with it.

The starter template still emitted `AXONN_DB_HOST` into a new product, hidden by a
wide allowlist row. The line is gone, and `Ops.Gates.SourceRules.OldNames` ignores
every row for a starter template, so no row can hide it again.

`lagrange.yaml` beside an `axonn.yaml` dropped the old file's entries, and the
reconcile syncs hosts from what it reads, so a model creating the new file would
have removed hosts. The reconcile now merges the two.

The notes claimed more than the code did about logging and rollback. They now say
which reads log, that no code checks the date, and what an older pin cannot see.

## Migration Plan

No code step runs. `platform/FR-080` already leaves a product's copy of the
generated-app variables alone, and the platform reads both, so a product moves
each name when it chooses, as `UPGRADING.md` lists. Each pin bump is a normal
deploy: converge, slot deploy, Caddy reload. An older pin still boots after a
rollback, because the variables and env files are written under both names. It
does not see what this pin wrote only under a new name, and `UPGRADING.md` lists
what each of those costs. The worst is a generated ref moved to
`refs/lagrange/generated`, whose workspace starts a new line of history at its
next build.

## Open Questions

None block this change.
