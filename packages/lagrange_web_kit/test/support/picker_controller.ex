defmodule LagrangeWeb.Test.PickerController do
  @moduledoc "A product's organization picker, as little of one as `LagrangeWeb.SessionBinding` needs."
  use Phoenix.Controller, formats: [:html]

  import Plug.Conn

  alias Lagrange.Accounts.Binding
  alias LagrangeWeb.SessionBinding

  def index(conn, _params), do: send_resp(conn, 200, "picker")

  def bind(conn, %{"tenant_id" => tenant_id}) do
    user = conn.assigns.current_user

    case SessionBinding.enter(conn, user, tenant_id) do
      {:ok, conn, return_to} ->
        redirect(conn, to: return_to)

      {:error, reason} ->
        conn
        |> put_resp_header("x-lagrange-binding-error", to_string(reason))
        |> send_resp(SessionBinding.refusal_status(reason), refusal(user, tenant_id, reason))
    end
  end

  defp refusal(user, tenant_id, :refused_by_product),
    do: Binding.refusal_message(user, tenant_id) || ""

  defp refusal(_user, _tenant_id, reason), do: to_string(reason)
end

defmodule LagrangeWeb.Test.PickerRouter do
  @moduledoc "A product router with the platform's routes and its own organization picker."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Router

  shell_pipelines()
  lagrange_routes(product: LagrangeWeb.Test.RoutedProduct)

  scope "/", LagrangeWeb.Test do
    pipe_through [:browser, :require_member]

    get "/organizations", PickerController, :index
    post "/organizations/:tenant_id", PickerController, :bind
  end
end
