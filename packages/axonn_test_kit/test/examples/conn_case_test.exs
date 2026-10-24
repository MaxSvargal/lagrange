defmodule KitTest.Examples.ConnCaseTest do
  use KitTest.ConnCase, async: true

  test "a request runs through the endpoint in the test process", %{conn: conn} do
    with_config(:axonn_test_kit, greeting: "hi")
    with_env(%{"KIT_REGION" => "eu"})

    assert %{"greeting" => "hi", "region" => "eu"} = conn |> get("/hello") |> json_response(200)
  end

  @tag config: [axonn_test_kit: [greeting: "tagged"]]
  test "the config tag declares the test's configuration", %{conn: conn} do
    assert %{"greeting" => "tagged"} = conn |> get("/hello") |> json_response(200)
  end
end
