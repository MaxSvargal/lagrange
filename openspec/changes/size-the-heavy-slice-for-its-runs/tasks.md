## 1. Role (`deployment/FR-1493`)

- [ ] 1.1 Write `deployment/FR-1493/S1` and `S2` first in `packages/lagrange_host/test/loop_host_heavy_slice_test.exs`, red on the base (14G, no drop-in). Then default `lagrange_loop_heavy_memory_high`/`_max` to a share of physical memory and write the Docker drop-in. Check first that `ManagedOOMPreference=` is honoured on a user unit on the host's systemd; if not, record that in the design and lower the heavy units' preference instead. Oracle: leaving the defaults at the prepush ceilings keeps S1 red. {tokens: 30000}

## 2. Gates

- [ ] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
