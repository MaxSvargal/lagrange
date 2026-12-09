defmodule Lagrange.Loop.StandScoreTest do
  # protects: coding-loop/FR-2191 report scores runs from the store and compares two settings
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.{Event, Loop}

  setup do
    LagrangeTestKit.Shell.capture()
  end

  @tag scenario: "coding-loop/FR-2191/S1"
  test "report --compare prints both groups with sizes, figures and the change", %{dir: dir} do
    for _ <- 1..6, do: run!(dir, "medium", 0.5, "pass")
    for _ <- 1..6, do: run!(dir, "high", 1.0, "send_back")

    Mix.Tasks.Lagrange.Stand.run(["report", "--compare", "coder_effort"])

    assert_received {:mix_shell, :info, [high]}
    assert_received {:mix_shell, :info, [medium]}
    assert_received {:mix_shell, :info, [change]}

    assert high =~ "coder_effort=high runs 6 usd/landed 1.0 sendbacks/change 1.0"
    assert medium =~ "coder_effort=medium runs 6 usd/landed 0.5 sendbacks/change 0.0"
    refute high =~ "too few"

    assert change =~
             "change coder_effort=high -> coder_effort=medium: usd_per_landed_task -0.5 sendbacks_per_change -1.0"
  end

  defp run!(root, effort, usd, verdict) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main"}, action: :start)

    event!(loop, "turn", %{
      "role" => "coder",
      "model" => "opus",
      "effort" => effort,
      "cost_usd" => usd,
      "wall_ms" => 1000
    })

    event!(loop, "reviewed", %{"verdict" => verdict})
    event!(loop, "closed", %{})
    Ash.update!(loop, %{outcome: :converged}, action: :finish)
  end

  defp event!(loop, kind, data) do
    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: loop.repo_root,
        change: "c",
        task: "1.1",
        kind: kind,
        data: data
      },
      action: :record
    )
  end
end
