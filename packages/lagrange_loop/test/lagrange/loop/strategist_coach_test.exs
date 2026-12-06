# protects: coding-loop/FR-2057 two orchestrators on one cause get one direction naming the same owner
defmodule Lagrange.Loop.StrategistCoachTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Direction, Fleet, Inbox}

  defp fleet_file(dir) do
    path = Path.join(dir, "fleet.exs")

    hosts = [
      %{name: "loop1", ssh: "loop@10.0.0.1", role: :loop, products: ["lagrange", "resher"]}
    ]

    File.write!(path, inspect(%{hosts: hosts}, limit: :infinity))
    path
  end

  defp slow_step(root) do
    Inbox.open(root, %{
      kind: "alert",
      addressee: "orchestrator",
      key: "alert:slow_step:test",
      reason: "the check step test runs slow",
      data: %{"key" => "slow_step:test"}
    })
  end

  defp coach(root, roots, dir) do
    runner = fn _host, product, _dir ->
      row =
        Fleet.here(roots[product],
          digest: [
            claims: fn _ -> %{} end,
            checkin: [state_dir: Path.join(dir, "state"), load: fn -> 4.0 end, cpus: 10]
          ]
        )

      {:ok, JSON.encode!(row)}
    end

    sender = fn row, attrs -> Direction.open(roots[row["product"]], attrs) end

    Mix.Tasks.Lagrange.Loop.command(~w(strategist coach --operator ann),
      root: root,
      fleet_runner: runner,
      strategist_sender: sender
    )
  end

  @tag scenario: "coding-loop/FR-2057/S2"
  test "coding-loop/FR-2057/S2 two orchestrators on one cause", %{dir: dir} do
    roots = Map.new(~w(lagrange resher), &{&1, repo!(Path.join(dir, &1), %{})})
    root = repo!(dir, %{}, config: "[fleet: [file: #{inspect(fleet_file(dir))}]]")

    slow_step(roots["lagrange"])
    slow_step(roots["resher"])

    LagrangeTestKit.Shell.capture()
    coach(root, roots, dir)

    for product <- ~w(lagrange resher) do
      assert [direction] = Direction.list(roots[product])
      assert direction.data["decision"] =~ ~r/^lagrange owns slow_step:test/
      assert direction.data["tool"] == "strategist"
      assert direction.data["operator"] == "ann"
    end

    coach(root, roots, dir)

    assert length(Direction.list(roots["lagrange"])) == 1
    assert length(Direction.list(roots["resher"])) == 1
    assert_received {:mix_shell, :info, ["no shared cause to coach"]}
  end
end
