# Lagrange

A framework for multi-tenant agent products on Elixir, Ash and Phoenix,
shipped as the Mix packages under `packages/`, and the gates that check a
product built on it (`gatehouse`, `gatehouse_openspec`).

## Consuming Lagrange from a product

A product pins this repository as one git dependency and takes each package
it needs as a path dependency into that checkout.

`lagrange.exs` at the product's root names the checkout, so a local clone
can stand in for the pinned one:

```elixir
System.get_env("LAGRANGE_PATH") || Path.join(__DIR__, "deps/lagrange")
```

The root `mix.exs` reads it and adds the pin:

```elixir
@lagrange "lagrange.exs" |> Path.expand(__DIR__) |> Code.eval_file() |> elem(0)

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

defp lagrange(package), do: Path.join([@lagrange, "packages", package])
```

`manager: :make` with `compile: false` keeps Mix from loading this
repository's workspace `mix.exs`, whose deps a product never needs; `app:
false` keeps it out of the product's applications. An app under the product
evaluates the same `lagrange.exs` and takes its runtime packages the same
way, e.g. `{:lagrange_engine, path: lagrange("lagrange_engine")}`.

`mix lagrange_gen.install` (from `lagrange_gen`) then adds the gate aliases,
the gatehouse deps, a default `.gatehouse.exs` and the git hooks. Bump the
pin with `mix lagrange.upgrade <ref>`: it rewrites `ref:`, updates the
dependency, runs the packages' upgraders and the precommit gate, and writes
the commit message to `tmp/lagrange_upgrade_message.txt`.

## Working in this repository

Agent and contributor guidance lives in [`CLAUDE.md`](CLAUDE.md). A
package's suite runs from its directory with
`MIX_DEPS_PATH=../../deps mix test`.
