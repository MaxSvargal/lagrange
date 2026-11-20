defmodule LagrangeWeb.Shell.LagrangeRoutesTest do
  use ExUnit.Case, async: true

  alias LagrangeWeb.Test.Router

  defp plug(method, path, router \\ Router) do
    case Phoenix.Router.route_info(router, method, path, "localhost") do
      %{plug: plug, plug_opts: action} -> {plug, action}
      :error -> :error
    end
  end

  @tag scenario: "web-shell/FR-410/S1"
  test "one call mounts sign-in, webhook and extension routes, and no product page" do
    assert {LagrangeWeb.AuthController, :front_door} = plug("GET", "/sign-in")
    assert {LagrangeWeb.AuthController, :request_reset} = plug("POST", "/reset")
    assert {LagrangeWeb.ConfirmationController, :show} = plug("GET", "/confirm_new_user/t")
    assert {LagrangeWeb.WebhookController, :receive} = plug("POST", "/webhooks/telegram")
    assert {LagrangeWeb.Test.PickerController, :index} = plug("GET", "/fixture")

    for {method, path} <- [
          {"GET", "/organizations"},
          {"GET", "/invitations/i"},
          {"GET", "/exports/t"}
        ],
        do: assert(:error = plug(method, path))

    assert Enum.any?(Router.__routes__(), &String.starts_with?(&1.path, "/auth/user/password"))
  end

  @tag subject: "Lagrange.Billing.Extension.routes/0/mounts-the-provider-notification"
  test "a product registering billing mounts the provider's notification route" do
    router = LagrangeWeb.Test.BillingRouter

    for path <- ["/billing/webhooks/stripe", "/billing/webhooks/credit-packs"] do
      assert {LagrangeWeb.BillingNotificationController, :receive} = plug("POST", path, router)
    end

    assert :error = plug("POST", "/billing/webhooks/stripe")
  end
end
