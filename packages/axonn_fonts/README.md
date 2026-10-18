# AxonnFonts

A captured page's typefaces, and what a built application may ship of them:

- `AxonnFonts.Fonts`: the families a page's stylesheets declare, mapped
  onto the hostable catalog, with a fallback when none can be kept.
- `AxonnFonts.FontCatalog`: every family Fontsource publishes under an open
  licence, embedded at compile time from `priv/fontsource_catalog.json`.
- `AxonnFonts.FontFaces`: a stylesheet's `@font-face` rules.
- `AxonnFonts.FontLicence`: the licence a TTF, OTF, WOFF or WOFF2 file
  declares about itself.
- `AxonnFonts.FontHosting`: fetches a reference's own faces through
  `AxonnSite.Fetch` and keeps those whose licence allows it. The caller
  passes `:destination` (as `AxonnSite.Address` takes it) and a `:store`.
- `AxonnFonts.FontSlug`: the lookup key and the file-name slug of a family.

The library reads no application environment.

## License

MIT. See `LICENSE`.
