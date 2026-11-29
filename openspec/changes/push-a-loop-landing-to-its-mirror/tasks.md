## 1. Push

- [ ] 1.1 (`coding-loop/FR-1545`) `HostProfile` takes `push:`; the `loop_host` role writes it from the account row, `true` by default when `origin` is the host's mirror. Test: a profile with `push: true` and a landing that records `pushed=true`.
- [ ] 1.2 (`coding-loop/FR-1546`) A landing prepush accepts a base ahead of the mirror only by this host's unpushed `landed` merges, and the next push carries them. Test: one unpushed landing, then another loop's landing.
