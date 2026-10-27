defmodule KitTest.Examples.AsOwnerTest do
  use KitTest.ConnCase, async: true

  test "as_owner sends the owner area's password from the app's config", %{conn: conn} do
    with_config(:lagrange_test_kit, owner_password: "open-sesame")

    assert [header] = conn |> as_owner(:lagrange_test_kit) |> get_req_header("authorization")
    assert header == Plug.BasicAuth.encode_basic_auth("owner", "open-sesame")
  end
end
