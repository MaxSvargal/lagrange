# Lagrange.Boundary

`use Lagrange.Boundary` is `use Boundary` whose `exports:` are the modules
of the boundary tagged `@moduledoc tier: :public` or `tier: :extension`, so
a package states its public surface once, in its moduledocs.

```elixir
defmodule MyLib do
  use Lagrange.Boundary, deps: [Logger]
end
```

A module belongs to the boundary that is its longest prefix among the
boundaries its package's `lib` declares. Passing `exports:` raises.

The package depends on `boundary` alone, so any package can use it.
