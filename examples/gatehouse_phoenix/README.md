# Gates and OpenSpec on a Phoenix app

A new Phoenix app with `mix igniter.install gatehouse_openspec` run on it, the
Claude Code plugin enabled and its own CI. See what it adds with
`git log -p -- mix.exs .gatehouse.exs .gitattributes`.

```bash
mix setup       # fetches dependencies, registers the merge driver, links the schemas
mix precommit   # compile, unused lock entries, format, quarantine
mix prepush     # those, the affected tests, the OpenSpec checks
```

To run it against a checkout instead of Hex, set `GATEHOUSE_PATH` to its
`packages` directory.
