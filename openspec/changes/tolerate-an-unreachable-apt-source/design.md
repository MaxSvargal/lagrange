## Context

The apt module's `update_cache` fails the task when any source is unreachable, even if the packages asked for are installed.

## Decisions

### D1. A refresh task with `ignore_errors`, then a warning

Each refresh registers its result and sets `ignore_errors: true`; a `debug` task with `when: <result> is failed` prints `WARNING: apt could not refresh its package index ...` with the module's message. The install task has no `update_cache`, so a package that is absent still fails there. Alternative rejected: `failed_when: false` on the install, which would hide a missing package.

### D2. Test

A Molecule scenario cannot make a source unreachable without a network fixture the package does not have. The test reads the role tasks and checks the structure that gives the behaviour: no install task refreshes, each refresh ignores errors, registers, and has a warning task on the failure.
