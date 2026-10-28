## 1. Step

- [x] 1.1 `Gatehouse.Registries`, its baseline and report-then-ratchet mode. Verify: `--write` on Lagrange writes the first baseline; a second run passes. {no-behavior: baseline rows}
  - Decided 2026-10-29: one AST scan per file (`Gatehouse.Registries.Source`, SourceCache-cached, no app boot) feeds four adapters behind a `declared/1`/`used/1` behaviour.
  - Decided 2026-10-29: Lagrange's baseline lives at `ops/baselines/registries.baseline` beside the other baselines; `--write` on Lagrange wrote 7 rows and the next run passes. A stale row fails, so the baseline only shrinks.
  - Decided 2026-10-29: computed keys print as one reported line per adapter with their locations, not a line each, so precommit output stays short.
  - Decided 2026-10-29: the step joins `Ops.Gates.checks/0` after `complexity`, scoped to package lib/dev/test/config/priv, root config, the baseline and `.gatehouse.exs`.

## 2. Adapters

- [x] 2.1 Oban queues by extension. Verify: test keyed `testing/FR-307/S1`; oracle: the named worker and extensions.
  - Decided 2026-10-29: an extension is a package directory; a queue the repository's own `config/` declares, or a `kernel:` package declares, is free to every package. Lagrange names no kernel: its one foreign worker (`Lagrange.ModelAccess.MediaJob` on the engine's `trigger_convergence`) and the undeclared `observability` queue are baselined as real findings.
  - Decided 2026-10-29: `tenant_work` reads as declared and unused because `TenantWorker` takes its queue through `unquote(opts)`; that use is reported computed and the row baselined.
- [x] 2.2 Config keys, with product reads from the canary. Verify: test keyed `testing/FR-307/S2`; oracle: the key and location.
  - Decided 2026-10-29: only set-and-never-read fails; a read nothing sets is a knob the product sets, so that direction is not checked.
  - Decided 2026-10-29: a `config :app, Mod` key counts as read when `Mod` does `use ..., otp_app: :app` (Repo, Endpoint, Mailer, Ash); keys dependencies read go in `external:` (Lagrange: `ash_domains`); readers take `Mod`, `{Mod, app}` or `{Mod, app, funs}`.
  - Decided 2026-10-29: product reads come from `products:` checkout paths; Lagrange has no canary checkout in this tree, so it names none, and an absent product turns unused rows into reported-unverified lines.
- [x] 2.3 Env vars against the env template, with `ci_env:`. Verify: test keyed `testing/FR-307/S3`; oracle: the variable.
  - Decided 2026-10-29: the adapter is off until `env: [template:]` names a template; Lagrange has no `runtime.exs` and no env template, so it names none. A commented `# NAME=` line in the template declares the variable; a read with a default is still a read.
- [x] 2.4 Test subjects. Verify: test keyed `testing/FR-307/S4`; oracle: the file and module.
  - Decided 2026-10-29: a subject is a module of the repository's own namespaces a test calls, or a `describe` naming `A.B`/`A.B.f/1`; a mirrored test name is not one, since most Lagrange tests are named by behaviour. A module defined in any package's lib/dev/test/priv, a short `describe` name matching a defined module's tail, or a loadable module counts as compiled. Lagrange has none.
- [x] 2.5 Usage rules: enabling the step in a product. Verify: `mix precommit` passes. {no-behavior: docs}
  - Decided 2026-10-29: the usage-rules bullet names `env: [template:]`, `ci_env:`, `config: [readers:]` and the one-time `--write`.
