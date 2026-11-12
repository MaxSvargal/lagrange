## ADDED Requirements

### Requirement: `deployment/FR-311` - a deploy requests the published hosts after its cutover

After the health item `mix host.deploy` SHALL request over HTTPS the `published_sample` of `ops/host.exs` (all by default) of the active hostnames whose environment's latest deployment went live, at most three at once, waiting up to 120 s through the starting page. A host that answers 5xx other than the starting or not-published page by the end of the wait SHALL fail the deploy after its cutover, naming the host and `mix host.sites`. A release without the hosting extension is not probed.

#### Scenario: only environments whose latest deployment went live are listed {#deployment/FR-311/S1}
- **GIVEN** an environment whose latest deployment is live, one whose latest failed after an earlier live one, and one never deployed
- **WHEN** `Lagrange.Hosting.PublishedHosts.hostnames/0` reads
- **THEN** only the first environment's hostname is listed

#### Scenario: a published host answering 5xx fails the deploy {#deployment/FR-311/S2}
- **GIVEN** a cutover after which one published host answers 502, or the fault page of a failed sandbox
- **WHEN** the deploy requests it
- **THEN** the deploy exits 3 with `fail published:HOST` and the next step `mix host.sites`

#### Scenario: the starting page is waited through {#deployment/FR-311/S3}
- **GIVEN** a host that answers the starting page twice and then 200, and one that answers the not-published page
- **WHEN** the deploy requests them
- **THEN** the deploy passes and its summary counts one answered and one not published

#### Scenario: the sample bounds the requests {#deployment/FR-311/S4}
- **GIVEN** `published_sample: 1` and four published hosts
- **WHEN** the deploy requests them
- **THEN** it makes one request

### Requirement: `deployment/FR-312` - a deploy refuses a HEAD the default branch lacks

`mix host.deploy` SHALL fetch `origin`'s default branch and refuse, before any push, a HEAD that branch does not contain, naming the commit, the branch and the fix; `--allow-unmerged` SHALL deploy it anyway. A checkout without `origin` is not checked.

#### Scenario: an unmerged HEAD is refused {#deployment/FR-312/S1}
- **GIVEN** a checkout whose HEAD is one commit ahead of `origin/main`
- **WHEN** `mix host.deploy` runs
- **THEN** it raises naming the commit, `origin/main`, merging and pushing, and `--allow-unmerged`

#### Scenario: the flag or a merged HEAD deploys {#deployment/FR-312/S2}
- **GIVEN** the same checkout
- **WHEN** `mix host.deploy --allow-unmerged` runs, or HEAD is pushed to `main` first
- **THEN** the deploy runs

### Requirement: `deployment/FR-313` - `mix host.eval` evaluates code in the serving release

`mix host.eval FILE.exs` and `mix host.eval -e EXPRESSION` SHALL run `priv/bin/host-eval.sh` on the host as root with `LAGRANGE_PRODUCT` set, passing the code as one argument; the script SHALL evaluate it on the serving slot's node as the serving account with the slot's environment, as `host-health.sh` asks. A failing evaluation SHALL exit 1.

#### Scenario: the file's code reaches host-eval.sh {#deployment/FR-313/S1}
- **GIVEN** a product and an `.exs` file
- **WHEN** `mix host.eval FILE --dry-run` runs
- **THEN** it prints the `sudo -n env LAGRANGE_PRODUCT=… host-eval.sh` command carrying the code

#### Scenario: the exit status is the evaluation's {#deployment/FR-313/S2}
- **GIVEN** a host whose evaluation exits 0, then 1
- **WHEN** `mix host.eval` runs
- **THEN** it reports `ok eval FILE`, then raises naming the exit status

### Requirement: `deployment/FR-314` - `mix host.sites` requests and wakes the published sites

`mix host.sites` SHALL list the published hostnames from the serving release, request them as `FR-311` does, a `--batch` (3) at a time, and print one `published:HOST` item each; a 5xx other than the starting or not-published page SHALL exit 1. With `--wake` it SHALL first ask the release to start each failed sandbox of a batch.

#### Scenario: each host's answer is reported {#deployment/FR-314/S1}
- **GIVEN** two published hosts answering 200 and 502
- **WHEN** `mix host.sites` runs
- **THEN** it prints `ok published:A answered 200` and `fail published:B answered 502`, and exits 1

#### Scenario: --wake starts each batch's failed sandboxes first {#deployment/FR-314/S2}
- **GIVEN** four published hosts
- **WHEN** `mix host.sites --wake --batch 3` runs
- **THEN** it evaluates the wake on the host twice, the first time for the first three hosts
