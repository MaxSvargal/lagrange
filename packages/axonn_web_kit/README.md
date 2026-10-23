# AxonnWebKit

The web code Studio and the admin console share, on Plug, Phoenix and
Phoenix LiveView only:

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
