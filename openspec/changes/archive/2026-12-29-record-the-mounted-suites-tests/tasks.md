## 1. Replaced on main

- [x] 1.1 Replaced by 46e0cbddc4: an affected run adds one lane with the mount on for each package that mounts derived suites (`Gatehouse.Tests.Lanes.plan/3`, `mounted_lanes_test.exs`), so a touched domain's derived suites run and the lanes that name files stay mount-off. The per-domain recorder key is dropped: it would only reuse a pass. {no-behavior: a record of landed work; no code changes here}
