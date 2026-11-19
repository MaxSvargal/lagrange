## ADDED Requirements

### Requirement: `deployment/FR-311` - a deploy requests the published hosts after its cutover

After the health item `mix host.deploy` SHALL request over HTTPS the `published_sample` of `ops/host.exs` (`:all` by default, else a positive count; anything else is refused when the file loads) of the attached hostnames whose environment's latest deployment went live, at most three at once. The platform's starting page, a `503` carrying `Retry-After` or the `Starting…` title, another 5xx and a missing answer SHALL be retried until the wait (120 s) ends. A host that by then answers anything but 2xx, the starting page or the not-published page SHALL fail the deploy after its cutover, naming the host and `mix host.sites`, and so SHALL a probe that raises; the fault page, a 3xx and a 4xx fail at once. The not-published page from a host in that set SHALL warn, naming it. A release without the hosting extension is not probed.

#### Scenario: only attached hosts of environments whose latest deployment went live are listed {#deployment/FR-311/S1}
- **GIVEN** an environment whose latest deployment is live with one attached and one released hostname, one whose latest failed after an earlier live one, and one never deployed
- **WHEN** `Lagrange.Hosting.PublishedHosts.hostnames/0` reads
- **THEN** only the first environment's attached hostname is listed

#### Scenario: a published host not answering 2xx fails the deploy {#deployment/FR-311/S2}
- **GIVEN** a cutover after which one published host answers 502 until the wait ends, no answer, the fault page, a 3xx or a 4xx, or the probe raises
- **WHEN** the deploy requests it
- **THEN** the deploy exits 3 with `fail published:HOST` and the next step `mix host.sites`, after one request for the fault page, the 3xx and the 4xx

#### Scenario: the starting page is waited through and the not-published page warns {#deployment/FR-311/S3}
- **GIVEN** a host that answers the starting page twice, with or without `Retry-After`, and then 200, and one that answers the not-published page
- **WHEN** the deploy requests them
- **THEN** the deploy passes with `warn published:HOST` for the second and a summary counting one 2xx answer

#### Scenario: the sample bounds the requests {#deployment/FR-311/S4}
- **GIVEN** `published_sample: 1` and four published hosts, or a `published_sample` of `0` or `"3"`
- **WHEN** the deploy requests them, or loads `ops/host.exs`
- **THEN** it makes one request, or refuses the file naming the value

### Requirement: `deployment/FR-312` - a deploy refuses a HEAD the default branch lacks

`mix host.deploy` SHALL fetch `origin`'s default branch, `origin/HEAD` or else the branch `git ls-remote --symref origin HEAD` names, and refuse, before any push, a HEAD that branch does not contain, naming the commit, the branch and the fix; `--allow-unmerged` SHALL deploy it anyway. An unknown default branch or a failed fetch SHALL refuse, naming why. A checkout without `origin`, and `--dry-run`, are not checked.

#### Scenario: an unmerged HEAD is refused {#deployment/FR-312/S1}
- **GIVEN** a checkout whose HEAD is one commit ahead of the default branch of `origin`, which `origin/HEAD` or `ls-remote` names, or whose default branch is unknown, or whose fetch fails
- **WHEN** `mix host.deploy` runs
- **THEN** it raises naming the commit, the branch, merging and pushing, and `--allow-unmerged`, or naming why

#### Scenario: the flag, a merged HEAD, no origin or a dry run deploys {#deployment/FR-312/S2}
- **GIVEN** the same checkout
- **WHEN** `mix host.deploy --allow-unmerged` runs, HEAD is pushed to `main` first, detached or not, `origin` is removed, or `--dry-run` is passed
- **THEN** the deploy runs

### Requirement: `deployment/FR-313` - `mix host.eval` evaluates code in the serving release

`mix host.eval FILE.exs` and `mix host.eval -e EXPRESSION` SHALL run `priv/bin/host-eval.sh` on the host as root with `LAGRANGE_PRODUCT` set, sending the code on its standard input and never in an argument list; the script SHALL have the serving slot's node, as the serving account with the slot's environment, read and evaluate it, as `host-health.sh` asks. A failing evaluation SHALL exit 1.

#### Scenario: the file's code reaches host-eval.sh on stdin {#deployment/FR-313/S1}
- **GIVEN** a product and an `.exs` file
- **WHEN** `mix host.eval FILE` runs, or `--dry-run`
- **THEN** it runs the `sudo -n env LAGRANGE_PRODUCT=… host-eval.sh` command with the code on stdin, and the dry run prints that command without the code

#### Scenario: the exit status is the evaluation's {#deployment/FR-313/S2}
- **GIVEN** a host whose evaluation exits 0, then 1
- **WHEN** `mix host.eval` runs
- **THEN** it reports `ok eval FILE`, then raises naming the exit status

### Requirement: `deployment/FR-314` - `mix host.sites` requests and wakes the published sites

`mix host.sites` SHALL list the published hostnames from the serving release, warning for each listed line that is no hostname, request them as `FR-311` does, `--batch` (1 to 4, default 3) at a time, and print one `published:HOST` item each; an answer `FR-311` fails SHALL exit 1. With `--wake` it SHALL ask the release to start each failed sandbox of a batch before requesting any host of it, and a wake that fails SHALL be a failing `wake` item.

#### Scenario: each host's answer is reported {#deployment/FR-314/S1}
- **GIVEN** two published hosts answering 200 and 502, a listing with a line that is no hostname, an empty listing, or `--batch 0`
- **WHEN** `mix host.sites` runs
- **THEN** it prints `ok published:A answered 200` and `fail published:B answered 502` and exits 1, warns naming the line, requests nothing, or refuses the batch

#### Scenario: --wake starts each batch's failed sandboxes first {#deployment/FR-314/S2}
- **GIVEN** four published hosts
- **WHEN** `mix host.sites --wake --batch 3` runs
- **THEN** it evaluates the wake on the host twice, for the first three hosts and then the fourth, each before any of its hosts is requested, and a wake that exits 1 fails the run
