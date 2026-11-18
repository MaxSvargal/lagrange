## Context

The host and its figures are in the proposal. Each decision below is the
smallest change that removes one cause.

## Decisions

### D1 - the nightly asks the product for its tiers task

`lagrange-prepush` already runs in the seat clone after `mix prepush`. It runs
`mix help test.tiers >/dev/null 2>&1` there first; exit 0 runs the tiers as
today, any other exit writes `tiers: none defined` to the log and the verdict
row's note and keeps `mix prepush`'s exit. Alternative rejected: a per-product
flag in `prepush-REPO.env`, which a product could forget the same way.

### D2 - the browser command on PATH

After the install and the shared-library check, `lagrange-browser` resolves the
full chromium of the pinned revision from `browsers.json` and links it as
`ACCOUNT_HOME/.local/bin/chromium` (`ln -sfn`), then runs it with `--version`;
a non-zero exit is `failed:`. The role runs the script once per account that
runs turns, as that account, so each pool user has its own cache and link. The
unit templates put `~/.local/bin` first on PATH (the loop unit already does).

### D3 - the share of the limit

The watch already counts the running loops of the database. It groups them by
`repo_root`, counts the repositories with a running loop or a startable change
this tick, and computes `share = max(1, div(limit, repos))`. A repository under
its share may start while the total is under the limit; when the total is at
the limit and this repository is under its share, the watch reports
`waiting: share N of M, held by <repo>: K` and the next loop of an over-share
repository that ends frees the slot for it: an over-share repository starts
nothing while another repository is under its share and waits. No running loop
is stopped.

### D4 - the load net of steal

`HostProfile.reading/0` adds `steal`, the share of CPU time in the steal column
of `/proc/stat` between two reads one tick apart. The admission compares
`load * (1 - steal)` with the bound. `load_per_core` joins the keys a host
profile may replace (`coding-loop/FR-140`).

### D5 - the implementation globs of the rewrite check

`Gatehouse.SourceRules.TestIntegrity` reads `integrity: [code: globs]` and
matches changed paths with `Gatehouse.Glob`; without the key it keeps today's
rule. The finding text names the globs.

## Risks

- D3 can leave a slot idle for one tick while an over-share loop ends; that is
  the price of never starving a repository.
- D4 on a host without a steal column reads steal 0, today's behaviour.
