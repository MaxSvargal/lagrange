defmodule AxonnAdminWeb.OperatorAuthTest do
  # Sync: the operator tick setting is global.
  use AxonnAdminKit.ConnCase, async: false

  # guards: an open admin page leaves when its operator's access is revoked, ahead of the standing tick

  import Phoenix.LiveViewTest
  import AxonnAdminWeb.OperatorFixtures

  @tag subject: "AxonnAdminWeb.OperatorAuth/a-revoked-operator-s-open-page-leaves"
  test "a revoked operator's open page leaves for sign-in on the broadcast", %{conn: conn} do
    operator = enrolled_operator()
    conn = sign_in(conn, operator)
    with_config(:axonn_admin, [{AxonnAdminWeb.OperatorAuth, tick_ms: 60_000}])
    {:ok, view, _html} = live(conn, "/")

    Phoenix.PubSub.broadcast(Axonn.PubSub, Axonn.Operators.socket_topic(operator.id), :disconnect)

    assert_redirect(view, "/sign-in")
  end
end
