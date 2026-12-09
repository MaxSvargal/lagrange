defmodule LagrangeWeb.Experiments.ConfigTest do
  @moduledoc "`LAGRANGE_EXPERIMENTS` concludes experiments and forces flags without a code change (`web-shell/FR-1954`)."
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Test

  alias LagrangeWeb.Experiments

  defmodule Front do
    use LagrangeWeb.Experiments.Declaration,
      key: :front,
      variants: [a: 5000, b: 5000],
      control: :a
  end

  defmodule Preview do
    use LagrangeWeb.Experiments.Declaration, key: :preview, flag: true, rollout: 2000
  end

  @tag scenario: "web-shell/FR-1954/S2"
  test "the setting concludes and forces, and the boot warns once about the undeclared key" do
    with_config(:lagrange_web_kit, [
      {LagrangeWeb.Experiments,
       [
         declarations: [Front, Preview],
         conclusions: Experiments.Config.parse("front=b,preview=on,ghost=x")
       ]}
    ])

    log =
      capture_log(fn -> assert LagrangeWeb.Extension.boot_checks()[:experiments].() == :ok end)

    assert [_warning] = Regex.scan(~r/ghost/, log)
    refute log =~ "front="

    for _browser <- 1..50 do
      conn =
        %{conn(:get, "/") | secret_key_base: String.duplicate("k", 64)}
        |> Experiments.Plug.call([])

      {conn, :b} = Experiments.variant(conn, :front)
      {conn, true} = Experiments.enabled?(conn, :preview)

      assert Experiments.assignments(conn) == %{
               front: %{variant: :b, forced: true},
               preview: %{variant: :on, forced: true}
             }
    end
  end
end
