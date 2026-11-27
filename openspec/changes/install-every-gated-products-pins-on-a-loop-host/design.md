## Context

Lagrange at `76b845e4e` on `origin/main` (61469e52a). The `toolchain` role installs `lagrange_toolchain_tools` at `lagrange_toolchain_pins[tool]` with `mise install` under `MISE_DATA_DIR` (`packages/lagrange_host/priv/ansible/roles/toolchain/tasks/install.yml:5`). For a loop host the two variables come from one Jinja expression over a single file (`packages/lagrange_host/lib/lagrange_host/playbook.ex:386`).

## Evidence

- `lagrange@ac9f901f2:mise.toml:14` added `"aqua:jqlang/jq" = "1.8.1"`; origin/main's `mise.toml` has no such line yet, so the product's pin moved ahead of the host.
- The red: `mise ERROR Failed to install aqua:jqlang/jq@1.8.1 ... /opt/mise/installs/aqua-jqlang-jq/1.8.1: Permission denied`, in train37-1125 before its first step (2026-11-25). The accounts that run gates have no write access to `/opt/mise`; only a converge, which runs as root, can install.
- The fix applied by hand: the pin added to dev-server-host (`06e4e5b`) and check-host-178 (`1b38b19`), then a converge limited to `--tags toolchain`.
- `packages/lagrange_host/lib/lagrange_host/loop_pins.ex:13` reads one `mise.toml` per declaration; `packages/gatehouse/lib/gatehouse/preflight/mise.ex:37` already finds the gap on the gate side but names `mise install`.

## Decisions

### D1. The union is read from the rows' checkouts

`LagrangeHost.LoopPins.read/1` keeps its refusal text and gains the list of roots: the declaring root first, then the checkout of each `lagrange_loop_checkout_repos` row. The playbook expression concatenates the `[tools]` bodies of those files before the dict is built, so the one regular expression still reads every line (`deployment/FR-248/S3`). The same tool at two versions refuses the converge, naming each file and line. Rejected: a second pin list in the host repository (the restatement that failed); a gate that installs for itself (the accounts cannot write `/opt/mise`).

### D2. The gate stops, and names the converge

`Gatehouse.Preflight.Mise` returns a gap whose fix is the host's converge limited to the `toolchain` tag. The gate runner maps a gap of this check, and a `mise` output holding `Failed to install`, to the `environment` kind `toolchain` of `testing/FR-1059`, which already exits 75 and writes no verdict. A step failing for any other reason stays `failed`.

### Reuse record

| Candidate | Verdict |
|---|---|
| `LagrangeHost.LoopPins` and the playbook pin expression | Adopted, read over several files |
| `Gatehouse.Preflight.Mise` | Adopted, fix text and kind changed |
| `testing/FR-1059` environment kind and exit 75 | Adopted unchanged |
| `packages/lagrange_host/test/host_loop_pins_test.exs` | Adopted as the pattern of the role test |

## Risks / Trade-offs

- [A checkout's pin changes mid-run] -> the converge reads the checkouts' files at its start; a later edit is the next converge's.
- [A product pins an unservable tool] -> the converge fails at its install read-back naming the tool, as for the host's own pins.

## Migration Plan

1. Land the union read and the gate stop.
2. Converge both hosts once; delete the restated lines from the host repositories when convenient.
3. Rollback: the host repositories' lines still win by being in the union.
