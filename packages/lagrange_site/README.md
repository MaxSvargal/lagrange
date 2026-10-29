# LagrangeSite

Reads a site someone else runs, under a destination policy the caller
supplies:

- `LagrangeSite.Fetch`: one URL under the whole policy. It connects to the
  approved address, follows redirects itself through the policy, and
  refuses a body over its cap.
- `LagrangeSite.Address`: where a fetch may go. The caller passes
  `destination: Module`, a module whose `resolve/2` answers
  `{:ok, destination}` or `{:error, refusal}`; with none, every address is
  refused.
- `LagrangeSite.Robots`, `LagrangeSite.Nav`, `LagrangeSite.Links`,
  `LagrangeSite.Discovery`: robots.txt, a page's navigation, the pages a brief
  links to, and a category search.
- `LagrangeSite.Digest` and `LagrangeSite.Html`: a page's readable text, and one
  attribute off a parsed element.

And a captured page's typefaces, and what a built application may ship of
them:

- `LagrangeFonts.Fonts`: the families a page's stylesheets declare, mapped
  onto the hostable catalog, with a fallback when none can be kept.
- `LagrangeFonts.FontCatalog`: every family Fontsource publishes under an open
  licence, embedded at compile time from `priv/fontsource_catalog.json`.
- `LagrangeFonts.FontFaces`: a stylesheet's `@font-face` rules.
- `LagrangeFonts.FontLicence`: the licence a TTF, OTF, WOFF or WOFF2 file
  declares about itself.
- `LagrangeFonts.FontHosting`: fetches a reference's own faces through
  `LagrangeSite.Fetch` and keeps those whose licence allows it. The caller
  passes `:destination` (as `LagrangeSite.Address` takes it) and a `:store`.
- `LagrangeFonts.FontSlug`: the lookup key and the file-name slug of a family.

The library reads no application environment. `LagrangeSite.Links` takes the
caller's `Task.Supervisor` as `:supervisor`.

## License

MIT. See `LICENSE`.
