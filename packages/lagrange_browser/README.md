# LagrangeBrowser

A sandboxed Chromium and its one guarded way out:

- `LagrangeBrowser.BrowserSandbox`: the sandbox a browser runs in, carrying
  this release's scripts from `priv/template-recorder`, with the image built
  from `priv/Dockerfile` where no browser root is set.
- `LagrangeBrowser.Render.Browser`: renders an HTML page at given widths and
  returns its shots, its layout facts and its crops.
- `LagrangeBrowser.Render.Resources`: fetches what a rendered document loads
  from the web through `LagrangeSite.Fetch`, for a sandbox with no network.
- `LagrangeBrowser.Capture.Browser`: loads a page of a live site and writes its
  snapshot to a directory the caller stores.
- `LagrangeBrowser.EgressProxy`: the forward proxy every request of a browser
  or an agent leaves through, refused by `LagrangeSite.Address` under the
  caller's `:destination`, with an optional `:tools` handler for `/mcp/<token>`
  on its own port.
- `LagrangeBrowser.EgressBridge`: carries a Docker capture sandbox's
  connections to its proxy.

`priv/ansible/roles/browser` installs the pinned playwright on the host,
after every extension's roles, for a product that depends on the package
(`deployment/FR-095`).

The caller passes `:destination` (as `LagrangeSite.Address` takes it) to the
proxy, renders and captures.

## Configuration

The library reads only its own application environment:

```elixir
config :lagrange_browser, LagrangeBrowser.BrowserSandbox,
  host_root: "/opt/my_app/browser",
  limits: %{cpu_limit: 2000, disk_quota_mb: 4096},
  memory_limit_mb: 3072
```

## License

MIT. See `LICENSE`.
