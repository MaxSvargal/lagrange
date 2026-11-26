## Decisions

### D1: `ManagedOOMPreference=avoid` on the rootless Docker user unit

systemd 255 on host 217 (`255.4-1ubuntu8.18`). `systemd.resource-control(5)`
there says that, for memory pressure, systemd-oomd respects the preference
when the unit's cgroup is owned by root, or when its owner is also the owner
of the monitored ancestor cgroup. The monitored cgroup is
`user@1000.service` (`ManagedOOMMemoryPressure=kill`), owned by the account,
and `docker.service` below it is owned by the same uid. So the preference is
honoured on the account's user unit and the heavy units need no lower
preference. The swap rule (root-owned only) does not apply: the kill seen on
2026-11-23 came from memory pressure.

### D2: Heavy slice ceilings

`MemoryHigh` is 35% of physical memory a heavy run, up to 70%; `MemoryMax` is
10 points above it. Two runs on a 31 GB host: about 21.7 GB high, 24.8 GB max,
above the 18.4 GB peak observed.
