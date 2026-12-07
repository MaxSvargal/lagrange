# protects: coding-loop/FR-2057 a trigger wakes the strategist between windows and each pass writes one record
defmodule Lagrange.Loop.StrategistPassTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land.{Main, Store}
  alias Lagrange.Loop.{Fleet, Orchestrator}

  defp fleet_file(dir) do
    path = Path.join(dir, "fleet.exs")

    hosts = [%{name: "loop1", ssh: "loop@10.0.0.1", role: :loop, products: ["alpha", "beta"]}]
    File.write!(path, inspect(%{hosts: hosts}, limit: :infinity))
    path
  end

  defp ago(minutes), do: DateTime.add(DateTime.utc_now(), -minutes, :minute)

  @tag scenario: "coding-loop/FR-2057/S1"
  test "coding-loop/FR-2057/S1 a red base wakes it between windows", %{dir: dir} do
    roots = Map.new(~w(alpha beta), &{&1, repo!(Path.join(dir, &1), %{})})
    root = repo!(dir, %{}, config: "[fleet: [file: #{inspect(fleet_file(dir))}]]")

    {:ok, _} =
      Orchestrator.put(roots["beta"], "vitals", "vitals:old", "a window closed", at: ago(90))

    {:ok, _} =
      Orchestrator.put(root, "strategy_pass", "strategy_pass:ann:earlier", "pass of ann",
        at: ago(20),
        data: %{"operator" => "ann", "trigger" => "window", "read" => ["fleet"], "did" => []}
      )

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

    polls = :counters.new(1, [])
    start = DateTime.utc_now()

    sleep = fn _ms ->
      :counters.add(polls, 1, 1)

      Main.write(Store.dir(roots["alpha"]), %{
        "sha" => "0123456789abcdef",
        "state" => "red",
        "steps" => ["test"]
      })
    end

    clock = fn -> DateTime.add(start, 60 * :counters.get(polls, 1)) end

    LagrangeTestKit.Shell.capture()

    Mix.Tasks.Lagrange.Loop.command(~w(strategist wait --operator ann --seconds 3600),
      root: root,
      fleet_runner: runner,
      strategist_sleep: sleep,
      strategist_clock: clock
    )

    assert_received {:mix_shell, :info, [woke]}
    assert woke =~ ~r/^red_base alpha: main 0123456789ab red at .* \(after 60 s\)$/
    refute_received {:mix_shell, :info, _}

    Mix.Tasks.Lagrange.Loop.command(
      ~w(strategist record --operator ann --trigger red_base --read fleet,alpha/main.json --did direction:1),
      root: root
    )

    assert [_earlier, pass] = Orchestrator.list(root, kind: "strategy_pass")
    assert pass.key =~ ~r/^strategy_pass:ann:/
    assert pass.data["trigger"] == "red_base"
    assert pass.data["read"] == ["fleet", "alpha/main.json"]
    assert pass.data["did"] == ["direction:1"]

    assert_raise Mix.Error, ~r/--read names the records/, fn ->
      Mix.Tasks.Lagrange.Loop.command(~w(strategist record --operator ann --trigger red_base),
        root: root
      )
    end

    assert length(Orchestrator.list(root, kind: "strategy_pass")) == 2
  end
end
