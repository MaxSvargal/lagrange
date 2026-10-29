# lagrange_site usage rules

## Fonts

- `LagrangeFonts.Fonts.choose/2` maps a page's stylesheets onto the hostable
  catalog; `LagrangeFonts.Fonts.requested/1` lists the families they ask for,
  and `LagrangeFonts.Fonts.open?/1` says whether a family may be hosted.
  When none can be kept, use `LagrangeFonts.Fonts.fallback_family/0`.
- `LagrangeFonts.FontCatalog.id/1` gives the Fontsource package id of a family.
  The refresh task reads `LagrangeFonts.FontCatalog.source/0`, writes to
  `LagrangeFonts.FontCatalog.path/0` and renders with
  `LagrangeFonts.FontCatalog.render/1`.
- `LagrangeFonts.FontHosting.host/2` fetches a reference's faces through
  `LagrangeSite.Fetch` and keeps only those whose licence allows hosting. Pass
  `:destination` and `:store`.
- Its limits are `LagrangeFonts.FontHosting.max_families/0`,
  `LagrangeFonts.FontHosting.max_faces/0`,
  `LagrangeFonts.FontHosting.max_face_bytes/0` and
  `LagrangeFonts.FontHosting.max_reference_bytes/0`. When a face is not
  hosted, the reason is one of `LagrangeFonts.FontHosting.reasons/0`.
