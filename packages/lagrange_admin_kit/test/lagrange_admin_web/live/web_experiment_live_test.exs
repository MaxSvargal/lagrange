defmodule LagrangeAdminWeb.WebExperimentLiveTest do
  @moduledoc "`/experiments/web` lists the declarations and reads each variant's result from the rollups (`admin-console/FR-064`)."
  use LagrangeAdminKit.ConnCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Phoenix.LiveViewTest

  defmodule Front do
    use LagrangeWeb.Experiments.Declaration,
      key: :front,
      variants: [a: 5000, b: 5000],
      control: :a,
      goals: [:brief]
  end

  defmodule Skewed do
    use LagrangeWeb.Experiments.Declaration,
      key: :skewed,
      variants: [a: 5000, b: 5000],
      control: :a
  end

  setup do
    with_config(:lagrange_web_kit, [
      {LagrangeWeb.Experiments, [declarations: [Front, Skewed], conclusions: [{"front", "b"}]]}
    ])
  end

  defp seed(metric, tags, count) do
    minute =
      DateTime.utc_now()
      |> DateTime.add(-1, :hour)
      |> Map.merge(%{second: 0, microsecond: {0, 0}})

    for {node, part} <- [{"web-1", div(count, 2)}, {"web-2", count - div(count, 2)}] do
      Lagrange.Observability.record_rollup!(
        %{
          metric: metric,
          minute: minute,
          node: node,
          tags: Map.new(tags),
          tags_key: Enum.map_join(tags, ",", fn {k, v} -> "#{k}=#{v}" end),
          kind: :counter,
          count: part
        },
        authorize?: false
      )
    end
  end

  defp enrolled(key, variant, count),
    do: seed("lagrange.experiment.enrolled.count", [experiment: key, variant: variant], count)

  defp goal(key, variant, goal, count),
    do:
      seed(
        "lagrange.experiment.goal.count",
        [experiment: key, variant: variant, goal: goal],
        count
      )

  describe "signed in" do
    @describetag given: [:operator]
    @describetag signed_in: :operator

    @tag scenario: "admin-console/FR-064/S1"
    test "the figures match the reference table", ctx do
      enrolled("front", "a", 1000)
      enrolled("front", "b", 1000)
      goal("front", "a", "brief", 100)
      goal("front", "b", "brief", 130)

      {:ok, view, _html} = live(ctx.conn, "/experiments/web?key=front&days=7")

      assert has_element?(view, "#variant-a-brief", "10.00% (8.29%–12.02%)")
      assert has_element?(view, "#variant-b-brief", "13.00% (11.06%–15.23%)")
      assert has_element?(view, "#variant-b-brief", "lift +30.0%")
      assert has_element?(view, "#variant-b-brief", "p 0.0355")
      refute has_element?(view, "#ratio-warning")
      assert has_element?(view, "#fixed-horizon")
    end

    @tag scenario: "admin-console/FR-064/S2"
    test "a skewed split raises the ratio warning", ctx do
      enrolled("skewed", "a", 1000)
      enrolled("skewed", "b", 1200)

      {:ok, view, _html} = live(ctx.conn, "/experiments/web?key=skewed")

      assert has_element?(view, "#variant-b", "1200")
      assert has_element?(view, "#ratio-warning", "Sample ratio mismatch")
    end

    @tag scenario: "admin-console/FR-064/S3"
    test "a concluded experiment shows its conclusion", ctx do
      {:ok, view, _html} = live(ctx.conn, "/experiments/web")

      assert has_element?(view, "#declaration-front[data-concluded=b]", "concluded at b")
      assert has_element?(view, "#declaration-skewed", "running")
    end
  end

  test "an anonymous request is sent to sign in", ctx do
    assert {:error, {:redirect, %{to: "/sign-in"}}} = live(ctx.conn, "/experiments/web")
  end
end
