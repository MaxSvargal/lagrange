defmodule Lagrange.Hosting.Test.WebProduct do
  @moduledoc "A product registering the web kit and hosting, for hosting's web face (`web-shell/FR-431`)."
  use Lagrange.Product

  identity do
    name("Hosted")
    currency(:usd)
  end

  extensions do
    extension(LagrangeWeb.Extension)
    extension(Lagrange.Hosting.Extension)
  end
end

defmodule Lagrange.Hosting.Test.Router do
  @moduledoc "A product router that mounts the extensions' routes with one call."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines()
  lagrange_routes(product: Lagrange.Hosting.Test.WebProduct)
end

defmodule Lagrange.Hosting.Test.InternalRouter do
  @moduledoc "The router a product's internal endpoint serves, mounting the loopback routes with one call."
  use Phoenix.Router
  import LagrangeWeb.Shell.Router

  lagrange_internal_routes(product: Lagrange.Hosting.Test.WebProduct)
end

defmodule Lagrange.Hosting.Test.ErrorJSON do
  @moduledoc "The test endpoint's error body."
  def render(template, _assigns),
    do: %{error: Phoenix.Controller.status_message_from_template(template)}
end

defmodule Lagrange.Hosting.Test.Endpoint do
  @moduledoc "A product endpoint calling the extensions' endpoint plugs before its parsers."
  use Phoenix.Endpoint, otp_app: :lagrange_hosting
  import LagrangeWeb.Shell.Router

  lagrange_endpoint_plugs(product: Lagrange.Hosting.Test.WebProduct)

  plug(Plug.Parsers,
    parsers: [:json],
    pass: ["*/*"],
    json_decoder: Jason
  )

  plug(Lagrange.Hosting.Test.Router)
end
