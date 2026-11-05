# Lagrange

A framework for multi-tenant agent products on Elixir, Ash and Phoenix,
shipped as the Mix packages under `packages/`, and the gates that check a
product built on it (`gatehouse`, `gatehouse_openspec`).

## Consuming Lagrange from a product

A product pins this repository as one git dependency and takes each package
it needs as a path dependency into that checkout.

The root `mix.exs` adds the pin and resolves the checkout in one private
function, so a local clone named by `LAGRANGE_PATH` can stand in for the
pinned one:

```elixir
defp deps do
  [
    {:lagrange,
     git: "https://github.com/GravitinoUp/lagrange.git",
     ref: "<sha>",
     manager: :make,
     app: false,
     compile: false},
    {:gatehouse, path: lagrange("gatehouse"), only: [:dev, :test], runtime: false},
    {:gatehouse_openspec,
     path: lagrange("gatehouse_openspec"), only: [:dev, :test], runtime: false}
  ]
end

defp lagrange(package),
  do:
    Path.join([
      System.get_env("LAGRANGE_PATH") || Path.expand("deps/lagrange", __DIR__),
      "packages",
      package
    ])
```

`manager: :make` with `compile: false` keeps Mix from loading this
repository's workspace `mix.exs`, whose deps a product never needs; `app:
false` keeps it out of the product's applications. An app under the product
has the same `lagrange/1`, with `"../../deps/lagrange"`, and takes its
runtime packages the same way, e.g.
`{:lagrange_engine, path: lagrange("lagrange_engine")}`.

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
the commit message to `tmp/lagrange_upgrade_message.txt`.

## Working in this repository

Agent and contributor guidance lives in [`CLAUDE.md`](CLAUDE.md). A
package's suite runs from its directory with
`MIX_DEPS_PATH=$PWD/../../deps mix test`. The path is absolute on
purpose: Mix resolves a relative one from each dependency's directory, so
`packages/vendor/muontrap` would look for `elixir_make` in `packages/deps`.
