defmodule LagrangeAi.GatewayTest do
  # Sync: node_global, app_env -- LagrangeAi.Fake's requests and the :req_options env are shared by the whole run.
  use ExUnit.Case, async: false

  alias LagrangeAi.Fake
  alias LagrangeAi.Gateway

  setup do
    Fake.reset()
    on_exit(fn -> Application.put_env(:lagrange_ai, :req_options, plug: Fake) end)
  end

  defp answering(status, body) do
    Application.put_env(:lagrange_ai, :req_options,
      plug: fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(status, Jason.encode!(body))
      end
    )
  end

  test "a reply streams its text and ends with the tool calls" do
    Fake.script([%{text: "Hello there."}, %{tool_calls: [%{name: "list_tasks", input: %{}}]}])
    test = self()

    assert {:ok, %{text: "Hello there.", tool_calls: []}} =
             Gateway.chat(
               %{"messages" => [%{"role" => "user", "content" => "Hi"}]},
               &send(test, {:text, &1})
             )

    assert_received {:text, "Hello there."}

    assert {:ok, %{tool_calls: [%{name: "list_tasks", input: %{}, id: id}]}} =
             Gateway.chat(%{"messages" => []})

    assert is_binary(id)
    assert [%{"stream" => true}, %{"stream" => true}] = Fake.requests()
  end

  test "an application at its cap is told when the chat is available again" do
    answering(429, %{error: "cap_reached", resets_at: "2026-11-01T00:00:00Z"})
    assert {:error, {:cap_reached, ~U[2026-11-01 00:00:00Z]}} = Gateway.chat(%{"messages" => []})
  end

  test "a gateway that fails is unavailable, not a crash" do
    answering(502, %{error: "unavailable"})
    assert {:error, :unavailable} = Gateway.chat(%{"messages" => []})
    assert {:error, :unavailable} = Gateway.embed(["a"])
  end

  test "without a token or a gateway the chat is not configured" do
    Application.put_env(:lagrange_ai, :req_options, [])
    assert {:error, :not_configured} = Gateway.chat(%{"messages" => []})
  end

  test "texts sharing words embed close together" do
    assert {:ok, [kiln, firing, glaze]} =
             Gateway.embed([
               "the kiln fires stoneware",
               "stoneware fires in the kiln",
               "glaze orders ship"
             ])

    dot = fn a, b -> a |> Enum.zip(b) |> Enum.map(fn {x, y} -> x * y end) |> Enum.sum() end
    assert dot.(kiln, firing) > dot.(kiln, glaze)
    assert length(kiln) == 1536
  end
end
