## Why

On 2026-11-25 commit `ac9f901f2` ("Set up a product in one command 1.1") added one line to Lagrange's `mise.toml`, `"aqua:jqlang/jq" = "1.8.1"` (`lagrange@ac9f901f2:mise.toml:14`). The pin never reached the check host 178 or the dev server 130, and train37-1125 went red before its first step with `mise ERROR Failed to install aqua:jqlang/jq@1.8.1 ... /opt/mise/installs/aqua-jqlang-jq/1.8.1: Permission denied`. The gate accounts cannot write `/opt/mise`. The red cost one train (about 70 minutes of the Lagrange queue) and read as a code red.

The cause is where the host reads its tools. The `toolchain` role installs the `[tools]` lines of the declaring repository's own `mise.toml`: `lagrange_toolchain_pins` is read from `lagrange_repo_root/mise.toml` (`packages/lagrange_host/lib/lagrange_host/playbook.ex:386`, `packages/lagrange_host/lib/lagrange_host/loop_pins.ex:13`, `deployment/FR-248`). The two host repositories, dev-server-host and check-host-178, restate Lagrange's toolchain line by line under the comment "stated once (deployment/FR-004)". A pin added to the product's file is therefore invisible to the host until someone edits the host repository and converges. The orchestrator bridged it by adding the pin to both host repositories (commits `06e4e5b` and `1b38b19`) and converging with `--tags toolchain`.

The gate gave no help. `Gatehouse.Preflight.Mise.check/1` reads the checkout's pins and names the fix `mise install` (`packages/gatehouse/lib/gatehouse/preflight/mise.ex:37`, `packages/gatehouse/lib/gatehouse/preflight.ex:92`), which a gate account cannot run. When a step's own `mise exec` tries the install, the failure is an ordinary red (`testing/FR-1059` knows only disk, read-only and Docker causes).

## What Changes

- **A loop host installs the union of its pins (`deployment/FR-602`).** The `toolchain` play reads the `[tools]` lines of the declaring repository's `mise.toml` and of the `mise.toml` of every repository row whose checkout the host gates (or one source both read), so a product pin needs no host repository edit. One tool pinned to two versions refuses the converge naming both files.
- **A missing pin is an environment stop (`testing/FR-1555`).** A gate or train run that finds a pin of the checkout's `mise.toml` not installed, or whose `mise` fails installing one, ends `environment` with kind `toolchain` (exit 75, no verdict, as `testing/FR-1059`), naming the pin and the converge that installs it, and prints no `mise install` fix.
- **The play's tests carry the fault (`deployment/FR-603`).** A role test renders the install set for a host and a product checkout and goes red when a product pin is absent.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: the host's install set is the union of the host's and the gated products' pins.
- `testing`: a failed toolchain install is an environment stop.

## Impact

- `packages/lagrange_host/lib/lagrange_host/loop_pins.ex` and `packages/lagrange_host/lib/lagrange_host/playbook.ex` (the pin expression reads each checkout's file).
- `packages/gatehouse/lib/gatehouse/preflight/mise.ex` (the fix text and the stop).
- The host repositories can delete the lines they restate; no edit is required of them.

## Non-Goals

- Letting a gate account write `/opt/mise`: the gate accounts stay unable to install.
- A new converge tag or command; `--tags toolchain` exists.

## Assumptions

- `converge-a-loop-host-in-one-command` and `assert-the-gate-environment-after-a-converge` are approved and built: the first made `deployment/FR-248` read the repository's pins, the second checks the gate environment after a converge. `keep-lanes-from-filling-the-disk` holds `testing/FR-1059`, the environment kind this change extends.
