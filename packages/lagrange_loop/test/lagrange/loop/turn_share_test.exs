defmodule Lagrange.Loop.TurnShareTest do
  @moduledoc "Turn time as a fraction of active loop spans (coding-loop/FR-728)."
  use Lagrange.Loop.Case,
    async: false,
    reason: "changes the process working directory and captures the Mix shell"

  alias Lagrange.Loop.{Repo, Status}
  alias Lagrange.Loop.Store.{Event, Loop}

  defp event(loop, kind, seconds, data \\ %{}) do
    at = DateTime.new!(Date.utc_today(), ~T[00:00:00]) |> DateTime.add(seconds, :second)

    row =
      Ash.create!(Event, %{repo_root: loop.repo_root, loop_id: loop.id, kind: kind, data: data},
        action: :record
      )

    Repo.query!("update events set inserted_at = $1 where seq = $2", [at, row.seq])
  end

  defp start(root, name) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: [name]}, action: :start)
    event(loop, "loop_started", 0)
    loop
  end

  @tag scenario: "coding-loop/FR-728/S1"
  test "concurrent spans contribute their respective duration", %{dir: dir} do
    root = repo!(dir, %{})
    a = start(root, "a")
    b = start(root, "b")
    event(a, "turn", 600, %{"wall_ms" => 600_000})
    event(b, "turn", 700, %{"wall_ms" => 400_000})
    event(a, "turn", 800, %{"wall_ms" => 200_000})
    event(a, "loop_ended", 1000)
    event(b, "loop_ended", 1000)
    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "1", "--json"]) end)
    assert_receive {:mix_shell, :info, [text]}
    assert [%{"turn_share" => 60.0}, %{"turn_share" => 60.0}] = JSON.decode!(text)
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "1"]) end)
    assert line?()
  end

  defp line? do
    receive do
      {:mix_shell, :info, [text]} -> text =~ "turn share 60.0 % (target >= 80 %)" or line?()
    after
      0 -> false
    end
  end

  @tag scenario: "coding-loop/FR-728/S2"
  test "a parked hour and a second unfinished span are excluded", %{dir: dir} do
    root = repo!(dir, %{})
    loop = start(root, "a")
    event(loop, "turn", 300, %{"wall_ms" => 300_000})
    event(loop, "loop_ended", 400, %{"outcome" => "gating"})
    event(loop, "wake_started", 4000)
    event(loop, "turn", 4150, %{"wall_ms" => 150_000})
    event(loop, "loop_ended", 4200)
    open = start(root, "b")
    event(open, "turn", 100, %{"wall_ms" => 100_000})

    assert [%{"turn_share" => nil}, %{"turn_share" => 75.0}, %{"turn_share" => 75.0}] =
             Status.metrics(root, 2, DateTime.utc_now())
  end
end
