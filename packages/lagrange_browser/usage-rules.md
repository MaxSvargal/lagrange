# lagrange_browser usage rules

A sandboxed Chromium and its one guarded way out to the web.

- Render HTML with `LagrangeBrowser.Render.Browser` and load a live page with
  `LagrangeBrowser.Capture.Browser`. Both run in
  `LagrangeBrowser.BrowserSandbox`; never start a browser on the host.
- Every request a browser or an agent makes leaves through
  `LagrangeBrowser.EgressProxy`, which refuses an address
  `LagrangeSite.Address` refuses. Pass `:destination` to the proxy, renders
  and captures; never give a sandbox a direct network.
- Fetch what a rendered document loads with
  `LagrangeBrowser.Render.Resources`, which goes through `LagrangeSite.Fetch`.
- Configure only `config :lagrange_browser, LagrangeBrowser.BrowserSandbox`
  (`host_root`, `limits`, `memory_limit_mb`). The library reads no other
  application environment.
- The recorder scripts under `priv/template-recorder` ship with the release;
  do not copy them into a product.
- Name the package with `env: Mix.env()`, as the other path packages are.
