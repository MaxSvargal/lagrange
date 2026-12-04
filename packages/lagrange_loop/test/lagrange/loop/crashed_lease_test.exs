defmodule Lagrange.Loop.CrashedLeaseTest do
  # protects: coding-loop/FR-293 a loop that crashed, or whose unit is gone,
  # gives its change's key back: a recorded crash ends it, `stop` records
  # the stop when systemctl no longer knows the unit, and `reap` ends a loop
  # whose owner is gone and says so.
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Lagrange.Loop.{Crashes, Stop}
  alias Lagrange.Loop.Store.{Event, Lease, Loop, LoopMove}

  defp live!(root) do
    {:ok, loop} =
      LoopMove.start(%{repo_root: root, changes: ["c"], base: "main", kind: "code"})

    Ash.update!(loop, %{owner: "lagrange-loop-" <> String.slice(loop.id, 0, 8)}, action: :place)
  end

  # A `systemctl` that knows no unit: `stop` exits 5, `ActiveState` is inactive.
  defp gone!(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    path = Path.join(bin, "systemctl")

    File.write!(path, """
    #!/bin/sh
    for u; do :; done
    case "$*" in
      *ActiveState*) echo inactive ;;
      *" stop "*) echo "Failed to stop $u.service: Unit $u.service not loaded." >&2; exit 5 ;;
    esac
    """)

    File.chmod!(path, 0o755)
    bin
  end

  defp freed?(root, loop) do
    Ash.get!(Loop, loop.id).outcome != nil and
      Lease |> Ash.Query.filter(loop_id == ^loop.id) |> Ash.read!() == [] and
      LoopMove.holding(root, ["c"]) == []
  end

  test "a recorded crash ends its loop and gives its key back", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    loop = live!(root)

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: "c",
        kind: "crashed",
        data: %{"class" => "change"}
      },
      action: :record
    )

    assert [_] = LoopMove.holding(root, ["c"])
    assert [%{outcome: :failed}] = Crashes.settle(root)
    assert freed?(root, loop)
  end

  test "stop records the stop of a loop whose unit systemctl no longer knows", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    loop = live!(root)

    assert {:ok, %{outcome: :stopped}} =
             Stop.run(root, String.slice(loop.id, 0, 8), path: gone!(dir), timeout: 1_000)

    assert freed?(root, loop)
  end

  test "reap ends a loop whose unit is gone and says what it reaped", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    loop = live!(root)
    run = String.slice(loop.id, 0, 8)

    assert Stop.reap(root, run, gone!(dir)) =~ "reap: loop #{run} c ended failed"
    assert freed?(root, loop)
    assert [_] = events(loop, "orphaned")
    assert Stop.reap(root, run, gone!(dir)) =~ "already ended failed"
  end
end
