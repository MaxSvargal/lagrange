Recommended: yes, file it as written; nothing in Lagrange waits on the answer
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# File the transitive-deps issue with the usage_rules authors

An issue on a public tracker is posted from the owner's account, so only
the owner files it.

1. Open a new issue on the `usage_rules` repository (the package's source
   link on hex.pm).
2. Paste the title and body below as they are.
3. Add the issue's link to this change's `design.md`, under D6.

Title: `usage_rules.sync` skips a dependency reached only through a path dep

Body:

> `mix usage_rules.sync` (1.2.8) builds its package list in
> `discover_deps/1` from the `deps:` names of the root project and of each
> umbrella app, then keeps only those entries of
> `Mix.Project.deps_paths/0`. A package that arrives as a dependency of a
> path or git dependency is in `deps_paths/0` but in no `deps:` list, so
> its `usage-rules.md` and skills are never read, even when the config
> names it (for example inside a `skills: [build: [...]]` entry).
>
> Today a project works around it by declaring the package again in its
> own `mix.exs`, a line whose only job is to make the sync see it.
>
> Steps: a project whose `mix.exs` takes package `a` by `path:`, where
> `a` depends on package `b` and `b` ships `usage-rules.md`; name `:b` in
> the `usage_rules:` config; run `mix usage_rules.sync`. Expected: `b`'s
> rules are written. Actual: `b` is skipped without a message.
>
> Suggestion: when the config names a package explicitly, look it up in
> `deps_paths/0` (or the converger, as `usage_rules.list` does) even when
> no `deps:` list names it; or print one line for each named package that
> is not found, so the gap is visible.
