## Context

The key's input is a beam, so the check compares the injected code, not the
key: the `quote` bodies of each `defmacro` in a changed engine file, with
metadata stripped, against the base's. A difference in either direction is a
moved key. Formatting and comments change nothing.

## Decisions

- D1: reuse `Gatehouse.Base` and `Gatehouse.Actor.outcome/3`, as
  `Gatehouse.Readonly` does; the module lives in `ops` because it names one
  package.
- D2: the notice is any added CHANGELOG line matching `replay key`.
