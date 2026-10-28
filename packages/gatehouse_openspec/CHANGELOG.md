# Changelog

## Unreleased

- `mix gatehouse.openspec.schemas` links `openspec/schemas` to the shipped
  schemas of the `gatehouse_openspec` the project resolved, read at run
  time, and `mix gatehouse.openspec.check` repairs that link first. A file
  or directory already at that path is refused and named for what it is.

- Ships the process defaults under `priv/openspec/`: the `axonn` and
  `axonn-minimal` schemas, the `scr.md` and `question.md` templates and the
  process principles.
- Ships the `openspec-*` agent skills under `usage-rules/skills/`, for a
  project's `usage_rules` `package_skills`.

## 0.1.0

- First release: the OpenSpec process checks and the mutation recorder,
  extracted from the Axonn repository's `openspec.check` tasks.
