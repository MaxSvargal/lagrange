# AxonnWebKit

The web framework an Axonn product mounts:

- `AxonnWeb`: `use AxonnWeb, :live_view` and its siblings, layouts, the
  error views and the `AxonnWeb.Gettext` backend, which reads the
  catalogue `config :axonn_web, AxonnWeb.Gettext, priv:` names.
- `AxonnWeb.Shell`: the studio shell and its UI kit. The product passes its
  panes; the shell names no product module.
- Sign-in, passkeys, organizations and invitations: the auth, confirmation,
  invitation and organization controllers, the plugs and the live hooks.
- `AxonnWeb.Interaction`: every studio interaction and its responsiveness tier.
- `AxonnWeb.InternalEndpoint`: the loopback endpoint; it dispatches to the
  router its `:router` config names.
- `AxonnWebKit.Routes`: the kit's `~p` paths verify against the router
  `config :axonn_web, AxonnWeb, router:` names; `verify!/1` checks them.
- `AxonnWebKit.Download`: an RFC 6266 disposition, one body streamed whole
  or as one byte range, and a STORE/Zip64 archive written as it streams.
  The object read is a function the caller passes.
- `AxonnWebKit.SecurityHeaders` and `AxonnWebKit.CSP`: the headers an
  endpoint sets on every response, and a policy built from directives.
- `AxonnWebKit.Origin`: an endpoint's `scheme://host[:port]` origin and the
  live socket's same-origin check.
- `AxonnWebKit.LiveAuth`: the `on_mount` step that ends a live view when its
  session is revoked.
- `assets/js/passkey/`: the browser half of the passkey ceremonies.

## License

MIT. See `LICENSE`.
