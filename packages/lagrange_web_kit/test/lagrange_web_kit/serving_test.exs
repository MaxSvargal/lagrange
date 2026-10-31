defmodule LagrangeWebKit.ServingTest do
  # Sync: app_env -- draining flips the node-wide serving flag.
  use ExUnit.Case, async: false

  import Plug.Test

  alias Lagrange.Platform.Serving
  alias LagrangeWebKit.Serving, as: Plug

  setup do
    on_exit(&Serving.reset/0)
  end

  defp ask(path), do: :get |> conn(path) |> Plug.call([])

  @tag scenario: "deployment/FR-121/S1"
  test "a slot answers both serving paths, and draining answers on both" do
    for path <- ["/_lagrange/serving", "/_axonn/serving"] do
      assert %{status: 200, resp_body: "serving", halted: true} = ask(path)
    end

    Serving.stop()

    for path <- ["/_lagrange/serving", "/_axonn/serving"] do
      assert %{status: 503, resp_body: "draining"} = ask(path)
    end

    refute ask("/_other/serving").halted
  end
end
