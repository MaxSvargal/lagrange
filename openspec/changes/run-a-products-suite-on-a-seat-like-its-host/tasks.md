## 1. Seats get what the product's host gives it

- [ ] 1.1 A loop repository row's `packages:` are installed on the host by the loop play.
- [ ] 1.2 A row with `cgroup: true` starts its seat units with `Delegate=yes` and a leaf for the gate, and sets `cgroup_env` to the delegated subtree.
- [ ] 1.3 A converge that adds the loop owner to a group restarts the owner's user manager when it is idle, and the read-back checks the manager's groups.
