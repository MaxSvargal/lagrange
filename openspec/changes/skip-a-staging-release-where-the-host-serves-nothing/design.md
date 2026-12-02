## Context

A host that serves nothing cannot finish a release deploy, so the failure is certain and only costs a prepush, a build and a hold.

## Decisions

- D1. Probe the script path with `File.exists?/1`, injectable as `:served?` for tests. Alternative rejected: return `{:waiting, reason}`, which implies a later retry.
- D2. `deploy:` and `host.deploy` modes are unchanged.
