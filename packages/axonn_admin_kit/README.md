# AxonnAdminKit

The platform's operator console, which a product mounts:

- Sign-in, enrollment, step-up and the idle timeout for operators.
- The tenant, user, thread, run, agent, prompt, experiment, billing,
  webhook and observability pages.
- `AxonnAdminWeb.ProductAdmin`: the declaration a product adds its own
  sidebar pages, run and tenant sections and prompt previews with.

A product mounts the kit with one endpoint:

```elixir
defmodule MyAdminWeb.Endpoint do
  use AxonnAdminKit.Endpoint,
    otp_app: :my_admin,
    router: MyAdminWeb.Router,
    product_admin: MyAdminWeb.Admin,
    studio: {:my_web, MyWeb.Endpoint},
    gallery: {:my_web, MyWeb.GalleryEndpoint}
end
```

and names it in `config :axonn_admin_kit, endpoint: MyAdminWeb.Endpoint`.
Its router `use`s `AxonnAdminWeb.Routes` and puts its own routes in
`operator_routes`.

## License

MIT. See `LICENSE`.
