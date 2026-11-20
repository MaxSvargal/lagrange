# protects: the host seats file adds check hosts to a checkout's seats, keyed by its main checkout's name, and a workstation with no host file reads the user's seats file (testing/FR-1437, testing/FR-1444/S1)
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

  @tag scenario: "testing/FR-1444/S1"
  test "a workstation without a host file takes the user's seats", %{root: root, tmp_dir: dir} do
    home = Path.join(dir, "config")
    File.mkdir_p!(Path.join(home, "lagrange"))

    File.write!(
      Path.join(home, "lagrange/heavy-seats.exs"),
      ~s([{"lagrange", [{"check", [host: "gate@check"]}]}])
    )

    Config.put_scoped(:env, %{
      "GATEHOUSE_HEAVY_SEATS" => nil,
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "XDG_CONFIG_HOME" => home
    })

    Config.put_scoped(:host_seats_file, Path.join(dir, "absent.exs"))
    assert [%{name: "dev1@main"}, %{name: "check", repo: "lagrange"}] = Remote.seats(root)

    File.write!(
      Path.join(home, "lagrange/heavy-seats.exs"),
      ~s([{"lagrange", [{"mine", [host: "gate@mine"]}]}])
    )

    Config.put_scoped(:host_seats_file, Path.join(dir, "heavy-seats.exs"))

    assert [%{name: "dev1@main"}, %{name: "check", host: "gate@check", remote: _}] =
             Remote.seats(root)
  end
end
