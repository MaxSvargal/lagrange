[
  import_deps: [:phoenix, :ash_phoenix, :backpex, :ash_backpex],
  plugins: [Phoenix.LiveView.HTMLFormatter],
  inputs: ["{mix,.formatter}.exs", "{lib,test}/**/*.{heex,ex,exs}"],
  # ash_backpex ships no `.formatter.exs`: its `backpex do` DSL, as the screens use it.
  locals_without_parens: [
    action: 2,
    display_field: 1,
    field: 1,
    field: 2,
    filter: 1,
    filter: 2,
    init_order: 1,
    label: 1,
    layout: 1,
    live_resource: 1,
    load: 1,
    module: 1,
    plural_name: 1,
    resource: 1,
    singular_name: 1,
    # `LagrangeAdminWeb.ProductAdmin`'s DSL.
    page: 1,
    page: 2,
    preview: 2,
    section: 2
  ]
]
