# protects: coding-loop/FR-10295 the last stop of a task decides; coding-loop/FR-10313 the newest run of the base decides
defmodule Lagrange.Loop.NewestEventTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Blocked, InheritedRed}
  alias Lagrange.Loop.Store.Event

  defp event!(root, kind, data) do
    Ash.create!(
      Event,
      %{repo_root: root, change: "c", task: "1.1", kind: kind, data: data},
      action: :record
    )
  end

  test "a stop is a repeat only of the task's last stop", %{dir: dir} do
    event!(dir, "stopped", %{"edited" => false, "base_hold" => "old"})
    event!(dir, "stopped", %{"edited" => false, "base_hold" => "new"})

    assert Blocked.repeat?(dir, "c", "1.1", "new")
    refute Blocked.repeat?(dir, "c", "1.1", "old")
  end

  test "the newest recorded run of a tree is its verdict", %{dir: dir} do
    run = &%{"tree" => "t", "gate" => "prepush", "outcome" => "red", "failing" => [&1]}
    event!(dir, "gate_run", run.("first"))
    event!(dir, "gate_run", run.("second"))

    recorded = InheritedRed.recorded(dir, "t", "prepush", "other")
    assert inspect(recorded) =~ "second"
    refute inspect(recorded) =~ "first"
  end
end
