# protects: the host seats file adds check hosts to a checkout's seats, keyed by its main checkout's name (testing/FR-1437)
defmodule Gatehouse.HeavyHostSeatsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Gatehouse.HeavyRun.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    file = Path.join(dir, "heavy-seats.exs")

    File.write!(file, """
    [
      lagrange: [check: [host: "gate@check", remote: "gate@check:/srv/git/lagrange.git"]],
      resher: [other: [host: "gate@other"]]
    ]
    """)

    Config.put_scoped(:env, %{"GATEHOUSE_HEAVY_SEATS" => file, "GATEHOUSE_LOCAL_ONLY" => nil})

    root = Path.join(dir, "lagrange")
    File.mkdir_p!(Path.join(root, ".git/worktrees/slot-3"))

    File.write!(
      Path.join(root, ".gatehouse.exs"),
      ~s([handback: [host: "dev1@main", path: "/home/dev1/prepush/lagrange"]])
    )

    {:ok, root: root}
  end

  @tag scenario: "testing/FR-1437/S1"
  test "a host file adds a check host", %{root: root} do
    assert [
             %{name: "dev1@main", repo: "lagrange"},
             %{
               name: "check",
               host: "gate@check",
               repo: "lagrange",
               remote: "gate@check:/srv/git/lagrange.git"
             }
           ] = Remote.seats(root)
  end

  @tag scenario: "testing/FR-1437/S2"
  test "a linked worktree takes its main checkout's seats", %{root: root, tmp_dir: dir} do
    slot = Path.join(dir, "slot-3")
    File.mkdir_p!(slot)
    File.cp!(Path.join(root, ".gatehouse.exs"), Path.join(slot, ".gatehouse.exs"))
    File.write!(Path.join(slot, ".git"), "gitdir: #{root}/.git/worktrees/slot-3\n")

    assert Enum.any?(Remote.seats(slot), &(&1.name == "check"))
  end
end
