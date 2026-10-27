defmodule SecondProduct.HelloTest do
  use SecondProduct.ConnCase, async: true

  test "says the configured greeting", %{conn: conn} do
    with_config(:second_product, greeting: "hola")
    with_env(%{"SECOND_PRODUCT_REGION" => "sa"})

    assert %{"greeting" => "hola", "region" => "sa"} =
             conn |> get("/hello") |> json_response(200)
  end

  @tag config: [second_product: [greeting: "tagged"]]
  test "takes the config: tag", %{conn: conn} do
    assert %{"greeting" => "tagged", "region" => "us"} =
             conn |> get("/hello") |> json_response(200)
  end
end
