# AxonnBrowser

A sandboxed Chromium and its one guarded way out:

- `AxonnBrowser.BrowserSandbox`: the sandbox a browser runs in, carrying
  this release's scripts from `priv/template-recorder`, with the image built
  from `priv/Dockerfile` where no browser root is set.
- `AxonnBrowser.Render.Browser`: renders an HTML page at given widths and
  returns its shots, its layout facts and its crops.
- `AxonnBrowser.Render.Resources`: fetches what a rendered document loads
  from the web through `AxonnSite.Fetch`, for a sandbox with no network.
- `AxonnBrowser.Capture.Browser`: loads a page of a live site and writes its
  snapshot to a directory the caller stores.
- `AxonnBrowser.EgressProxy`: the forward proxy every request of a browser
  or an agent leaves through, refused by `AxonnSite.Address` under the
  caller's `:destination`, with an optional `:tools` handler for `/mcp/<token>`
  on its own port.
- `AxonnBrowser.EgressBridge`: carries a Docker capture sandbox's
  connections to its proxy.

The caller passes `:destination` (as `AxonnSite.Address` takes it) to the
proxy, renders and captures.

## Configuration

The library reads only its own application environment:

```elixir
config :axonn_browser, AxonnBrowser.BrowserSandbox,
  host_root: "/opt/axonn/browser",
  limits: %{cpu_limit: 2000, disk_quota_mb: 4096},
  memory_limit_mb: 3072
```

## License

MIT. See `LICENSE`.
