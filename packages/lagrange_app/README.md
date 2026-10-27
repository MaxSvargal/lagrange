# LagrangeApp

What an application written by `lagrange_gen` runs on. Its Repo installs the
PostgreSQL extensions through `LagrangeApp.Extensions.Migration`, and the
platform runs two checks inside it:

| Command | What it does |
| --- | --- |
| `LagrangeApp.Probe.command/0` | drives every page and operation as a visitor would and prints what failed |
| `LagrangeApp.Wiring.command/0` | reports form actions, links and events that reach no route or handler |

An application depends on it in every environment, by its copy under
`vendor/` until the SDK is published:

```elixir
{:lagrange_app, path: "vendor/lagrange_app"}
```

`LazyHTML` and `Phoenix.ConnTest`, which the probe drives pages with, are
optional: an application lists them for its tests, and a production build
does without them.
