# protects: a seat that names this machine is left out of the remote seats, so the machine is never asked over ssh as its own remote seat (testing/FR-1452)
defmodule Gatehouse.HeavyOwnSeatTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Gatehouse.HeavyRun.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    Config.put_scoped(:env, %{
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "heavy-seats.exs"),
      "GATEHOUSE_LOCAL_ONLY" => nil
    })

    root = Path.join(dir, "lagrange")
    File.mkdir_p!(root)
    {:ok, root: root, dir: dir}
  end

  defp write(root, dir, handback, seats) do
    File.write!(
      Path.join(root, ".gatehouse.exs"),
      ~s([handback: [host: "#{handback}", path: "/home/dev1/prepush/lagrange"]])
    )

    File.write!(Path.join(dir, "heavy-seats.exs"), inspect(lagrange: seats))
  end

  defp hostname do
    {:ok, name} = :inet.gethostname()
    to_string(name)
  end

  @tag scenario: "testing/FR-1452/S1"
  test "the handback seat on this machine is dropped, another host stays", %{root: root, dir: dir} do
    write(root, dir, "dev1@" <> hostname(), check: [host: "gate@check.example"])

    assert [%{name: "check", host: "gate@check.example"}] = Remote.seats(root)

    write(root, dir, "dev1@main.example", check: [host: "gate@check.example"])

    assert [%{name: "dev1@main.example"}, %{name: "check"}] = Remote.seats(root)
  end

  @tag scenario: "testing/FR-1452/S2"
  test "a seat at this machine's address or localhost is dropped", %{root: root, dir: dir} do
    write(root, dir, "dev1@127.0.0.1",
      loop: [host: "dev1@localhost"],
      six: [host: "gate@[::1]"],
      check: [host: "gate@check.example"]
    )

    assert [%{name: "check"}] = Remote.seats(root)
  end
end
