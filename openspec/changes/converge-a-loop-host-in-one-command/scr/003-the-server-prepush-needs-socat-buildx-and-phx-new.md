# SCR-003: the server prepush needs socat, docker-buildx and the phx_new archive, which no requirement names

Status: accepted

Recommended: add the three tools to `deployment/FR-248` (socat and the `phx_new` archive), `deployment/FR-252` (buildx for each rootless engine) and `deployment/FR-251` (their read-back), and let tasks 4.5 and 5.2 land them.

## Trigger

Signature: missing requirement
Criterion: `deployment/FR-248`, `deployment/FR-251` and `deployment/FR-252` of this change
Iterations affected: 1 (the server prepush on `c669a3d37` failed three tests)
Cost to date on this criterion: $0.00

## Current text

`deployment/FR-248` names the tools a loop account needs: the pins of `mise.toml`, and `tmux`, `inotify-tools` and `git` from apt. `deployment/FR-252` names the engine packages and says the test kit's containers start under each account's rootless `dockerd`. `deployment/FR-251` reads each executable of FR-248 against its pin, `docker info`, `inotifywait` and the agent CLI.

## Why the converge cannot satisfy it

The server prepush ran three tests that need what the requirements do not list, and the orchestrator installed each by hand on `dev1`:

- `socat`, for the loopback bridge out of the network namespace in `lagrange_model_access`'s `DelegatedConfinementTest`. The `base` role already installs it on every play, but nothing reads it back for a loop account, so a host whose package list is replaced by a declaration loses it unnoticed.
- `docker-buildx-plugin`, because the browser recorder image uses `RUN --mount`, which needs BuildKit; the `docker-browser` tier fails without it. It must work for each account's rootless engine, not only the system one.
- The Hex archive `phx_new`, for each loop account, because `gatehouse`'s `InstallTest` runs `mix phx.new`. Archives live in the account's own `~/.mix/archives`, so a system install does not reach it.

A host built by `mix host.converge` would fail the same three tests until a person repeats the stopgap.

## Fault layer

Spec

The requirements list the loop host's tools and omit these three.

## Proposed replacement

Append to `deployment/FR-248`: "The play SHALL also keep `socat` installed and, for each loop account, install the Hex archive `phx_new` (the version `lagrange_phx_new_version` names when set, else the newest) as that account with `mix archive.install hex phx_new --force`, only when the account lacks it, after `mix local.hex --force --if-missing`."

Append to `deployment/FR-252`: "The play SHALL install `docker-buildx-plugin` from Docker's apt repository beside the engine packages, and SHALL read back as each account, with its rootless socket, that `docker buildx version` answers."

Append to `deployment/FR-251`: "It SHALL also read `socat` on each account's `PATH`, `docker buildx version` with the account's rootless socket, and the archive `phx_new` in the output of `mix archive`, one row each."

with one scenario S6 in FR-251: a stubbed remote where `dev2` lacks `socat`, `docker buildx version` fails, and `mix archive` lists no `phx_new` prints three `fail` rows naming `dev2` and each item, each followed by `next: mix host.converge --host NAME`, and exits non-zero.

## Behavior change?

**YES**

The converge installs one more apt package, one more apt package for Docker, and one archive per account, and the probe reads three more items.

## Consequence until accepted

Tasks 4.5 and 5.2 implement the proposal and are graded by their own tests, not by a scenario of the specs. The `docker-buildx-plugin` version is not pinned: `services.env` has no value for it because the Docker repository's version string was not read on a VM (`apt-cache madison docker-buildx-plugin`); the role takes `lagrange_docker_buildx_apt` when set and installs the newest otherwise. Everything else proceeds.

## Decision

By: person
Date: 2026-11-07
Rationale: as recommended
