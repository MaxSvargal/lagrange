defmodule LagrangeWeb.Shell.LagrangeRoutesTest do
  use ExUnit.Case, async: true

  alias LagrangeWeb.Test.Router

  defp plug(method, path) do
    case Phoenix.Router.route_info(Router, method, path, "localhost") do
      %{plug: plug, plug_opts: action} -> {plug, action}
      :error -> :error
    end
  end

  @tag scenario: "web-shell/FR-410/S1"
  test "one call mounts sign-in, organization, invitation, webhook and extension routes" do
    assert {LagrangeWeb.AuthController, :front_door} = plug("GET", "/sign-in")
    assert {LagrangeWeb.AuthController, :request_reset} = plug("POST", "/reset")
    assert {LagrangeWeb.ConfirmationController, :show} = plug("GET", "/confirm_new_user/t")
    assert {LagrangeWeb.OrganizationController, :index} = plug("GET", "/organizations")
    assert {LagrangeWeb.OrganizationController, :join} = plug("POST", "/organizations/t/join")
    assert {LagrangeWeb.InvitationController, :accept} = plug("POST", "/invitations/i/accept")
    assert {LagrangeWeb.WebhookController, :receive} = plug("POST", "/webhooks/telegram")
    assert {LagrangeWeb.OrganizationController, :index} = plug("GET", "/fixture")
    assert Enum.any?(Router.__routes__(), &String.starts_with?(&1.path, "/auth/user/password"))
  end
end
