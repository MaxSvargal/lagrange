defmodule LagrangeAdminWeb.OperatorAuthTest do
  use LagrangeAdminKit.ConnCase, async: true

  # guards: an open admin page leaves when its operator's access is revoked, ahead of the standing tick

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  @tag subject: "LagrangeAdminWeb.OperatorAuth/a-revoked-operator-s-open-page-leaves"
  test "a revoked operator's open page leaves for sign-in on the broadcast", %{conn: conn} do
    operator = enrolled_operator()
    conn = sign_in(conn, operator)
    with_config(:lagrange_admin_kit, [{LagrangeAdminWeb.OperatorAuth, tick_ms: 60_000}])
    {:ok, view, _html} = live(conn, "/")

    Phoenix.PubSub.broadcast(
      LagrangeAdminKit.TestPubSub,
      Lagrange.Operators.socket_topic(operator.id),
      :disconnect
    )

    assert_redirect(view, "/sign-in")
  end
end
