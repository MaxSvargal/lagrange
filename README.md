# Lagrange

A framework for multi-tenant agent products on Elixir, Ash and Phoenix,
shipped as the Mix packages under `packages/`, and the gates that check a
product built on it (`gatehouse`, `gatehouse_openspec`).

## Consuming Lagrange from a product

A product pins this repository as one git dependency and takes each package
it needs with one call, `{:name, lagrange(:name)}`, which gives the path into that checkout
and the `env:` the package needs; options of the line follow as `lagrange(:name) ++ [only: :test]`.
`gatehouse` and `lagrange_test_kit` add `override: true`: the packages take them as test-only
children without an `env:`, which the product's `env: Mix.env()` line would otherwise diverge from.

The root `mix.exs` adds the pin through `lagrange_source/1` and resolves
the checkout in `lagrange/1`, so a local clone named by `LAGRANGE_PATH`
can stand in for the pinned one:

```elixir
defp deps do
  [
    {:lagrange,
     lagrange_source(git: "https://github.com/GravitinoUp/lagrange.git", ref: "<sha>")},
    {:gatehouse, lagrange(:gatehouse) ++ [only: [:dev, :test], runtime: false, override: true]},
    {:gatehouse_openspec, lagrange(:gatehouse_openspec) ++ [only: [:dev, :test], runtime: false]}
  ]
end

defp lagrange(name) do
  checkout = System.get_env("LAGRANGE_PATH") || Path.expand("deps/lagrange", __DIR__)
  [path: Path.join([checkout, "packages", Atom.to_string(name)]), env: Mix.env()]
end

defp lagrange_source(pin) do
  case System.get_env("LAGRANGE_PATH") do
    nil -> pin ++ [manager: :make, app: false, compile: false]
    path -> [path: path, manager: :make, app: false, compile: false]
  end
end
```

With `LAGRANGE_PATH` set, the pin is a path dependency on that clone,
which Mix neither fetches nor checks against `mix.lock`: the lock keeps
the git pin byte for byte and nothing reads `deps/lagrange`
(`platform/FR-271`). Unset, it is the git pin. `mix lagrange_kernel.upgrade`
rewrites a literal `{:lagrange, git: ..., ref: ...}` pin into this form,
and `Lagrange.Product.Wiring.findings/1` names one left.

`manager: :make` with `compile: false` keeps Mix from loading this
repository's workspace `mix.exs`, whose deps a product never needs; `app:
false` keeps it out of the product's applications. An app under the product
has the same `lagrange/1`, with `"../../deps/lagrange"`, and takes its
runtime packages the same way, e.g.
`{:lagrange_engine, lagrange(:lagrange_engine)}`.

That is the only place a product names the checkout (`platform/FR-079`).
Each package carries its own defaults, so the product's config imports no
package `config/*.exs`, and its test helper takes the framework's
migrations from `LagrangeTestKit.migration_paths/0`.
`Lagrange.Product.Wiring.findings/1` lists any place left. A product still
on the old `lagrange.exs` layout moves with `mix lagrange.upgrade <ref>`.

`mix lagrange_gen.install` (from `lagrange_gen`) then adds the gate aliases,
the gatehouse deps, a default `.gatehouse.exs` and the git hooks. Bump the
pin with `mix lagrange.upgrade <ref>`: it rewrites `ref:`, updates the
dependency, runs the packages' upgraders and the precommit gate, and writes
the commit message to `tmp/lagrange_upgrade_message.txt`. It moves only to
a ref a branch or tag of the pin's `git:` URL holds, so no other clone of
the product is left with a ref it cannot fetch, and in a worktree whose
`deps` or `_build` links to another checkout's it first puts a copy of its
own in place of each link (`platform/FR-272`). Its fetching steps run with
`LAGRANGE_PATH` unset, so the lock records the new ref even in a checkout
that builds on a kit checkout.

Each checkout of a product can build on a kit checkout of its own: one
absolute path in `lagrange-path` inside the checkout's own git directory
(`git rev-parse --git-dir`). The `gatehouse-openspec` plugin's hooks run
`mix` there with that path as `LAGRANGE_PATH` and export it to the session,
so two worktrees of one product gate on two kit checkouts
(`verification/FR-1300`). `mix gatehouse.lane.new NAME --kit PATH` writes
the file for the lane it creates.

## Working in this repository

Agent and contributor guidance lives in [`CLAUDE.md`](CLAUDE.md). A
package's suite runs from its directory with
`MIX_DEPS_PATH=$PWD/../../deps mix test`. The path is absolute on
purpose: Mix resolves a relative one from each dependency's directory, so
`packages/vendor/muontrap` would look for `elixir_make` in `packages/deps`.
