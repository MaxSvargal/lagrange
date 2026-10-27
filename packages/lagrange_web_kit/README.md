# LagrangeWebKit

The web framework an Axonn product mounts:

- `LagrangeWeb`: `use LagrangeWeb, :live_view` and its siblings, layouts, the
  error views and the `LagrangeWeb.Gettext` backend, which reads the
  catalogue `config :axonn_web, LagrangeWeb.Gettext, priv:` names.
- `LagrangeWeb.Shell`: the studio shell and its UI kit. The product passes its
  panes; the shell names no product module.
- Sign-in, passkeys, organizations and invitations: the auth, confirmation,
  invitation and organization controllers, the plugs and the live hooks.
- `LagrangeWeb.Interaction`: every studio interaction and its responsiveness tier.
- `LagrangeWeb.InternalEndpoint`: the loopback endpoint; it dispatches to the
  router its `:router` config names.
- `LagrangeWebKit.Routes`: the kit's `~p` paths verify against the router
  `config :axonn_web, LagrangeWeb, router:` names; `verify!/1` checks them.
- `LagrangeWebKit.Download`: an RFC 6266 disposition, one body streamed whole
  or as one byte range, and a STORE/Zip64 archive written as it streams.
  The object read is a function the caller passes.
- `LagrangeWebKit.SecurityHeaders` and `LagrangeWebKit.CSP`: the headers an
  endpoint sets on every response, and a policy built from directives.
- `LagrangeWebKit.Origin`: an endpoint's `scheme://host[:port]` origin and the
  live socket's same-origin check.
- `LagrangeWebKit.LiveAuth`: the `on_mount` step that ends a live view when its
  session is revoked.
- `assets/js/passkey/`: the browser half of the passkey ceremonies.

## License

MIT. See `LICENSE`.
