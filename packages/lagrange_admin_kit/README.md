# LagrangeAdminKit

The platform's operator console, which a product mounts:

- Sign-in, enrollment, step-up and the idle timeout for operators.
- The tenant, user, thread, run, agent, prompt, experiment, billing,
  webhook and observability pages.
- `LagrangeAdminWeb.ProductAdmin`: the declaration a product adds its own
  sidebar pages, run and tenant sections and prompt previews with.

`mix igniter.install lagrange_admin_kit` writes the endpoint, router,
product admin and their config into a product. By hand, a product mounts the
kit with one endpoint:

```elixir
defmodule MyAdminWeb.Endpoint do
  use LagrangeAdminKit.Endpoint,
    otp_app: :my_admin,
    router: MyAdminWeb.Router,
    product_admin: MyAdminWeb.Admin,
    studio: {:my_web, MyWeb.Endpoint},
    gallery: {:my_web, MyWeb.GalleryEndpoint}
end
```

and names it in `config :lagrange_admin_kit, endpoint: MyAdminWeb.Endpoint`.
Its router `use`s `LagrangeAdminWeb.Routes` and puts its own routes in
`operator_routes`.

The endpoint's `:session_options` config is optional: the kit fills the key
and salts from the app's name and holds the cookie to `admin-console/FR-001`.
Its `:check_origin` config may narrow the live socket's origin check; turning
it off fails the compile.

## License

MIT. See `LICENSE`.
