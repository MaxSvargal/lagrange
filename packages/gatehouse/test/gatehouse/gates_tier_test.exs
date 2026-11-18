defmodule Gatehouse.GatesTierTest do
  @moduledoc """
  `testing/FR-1292`: a step of the cheap tier runs before every other step,
  and a red there skips the other steps, naming the cheap steps that failed,
  while every cheap step still reports. `GATEHOUSE_TIERS=off` adds no
  `needs`.

  Every step of the fixture gate starts after nothing (`after: []`), so only
  the tier orders them. The slow step writes a start marker; the tests assert
  on the marker and on the order of start and landing messages, never on
  wall time.
  """
  # protects: testing/FR-1292, a cheap red that lets a slow step start, a barrier that drops a cheap finding, or an off switch that keeps the barrier
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Gates, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    Config.put_scoped(:env, %{"GATEHOUSE_TIERS" => nil})
    {:ok, marker: Path.join(dir, "slow.started")}
  end

  defp step(name, run, opts) do
    parent = self()

    struct!(
      Step,
      [
        name: name,
        fix: {:edit, "x"},
        after: [],
        run: fn argv ->
          send(parent, {:started, name})
          run.(argv)
        end
      ] ++ opts
    )
  end

  # `slow` writes its marker, tells `relay` it started, and would then take
  # 30 s unless `quick`.
  defp gate(marker, a, b, quick \\ false, relay \\ nil) do
    [
      step("a", a, tier: :cheap),
      step("b", b, tier: :cheap, scope: "b"),
      step(
        "slow",
        fn _ ->
          File.write!(marker, "started")
          if relay, do: send(relay, :slow_started)
          unless quick, do: Process.sleep(30_000)
          {:warned, "late"}
        end,
        []
      )
    ]
  end

  defp failing(findings), do: fn _ -> {:error, Enum.join(findings, "\n")} end

  defp findings(results) do
    results
    |> Enum.flat_map(&String.split(&1.message || "", "\n", trim: true))
    |> Enum.filter(&(&1 =~ "finding"))
  end

  defp statuses(results), do: Enum.map(results, &{&1.step.name, &1.status, &1.blocked_by})

  defp events do
    {:messages, messages} = Process.info(self(), :messages)
    Enum.filter(messages, &match?({kind, _} when kind in [:started, :landed], &1))
  end

  defp before?(events, first, second),
    do: Enum.find_index(events, &(&1 == first)) < Enum.find_index(events, &(&1 == second))

  defp landed(parent), do: &send(parent, {:landed, &1.step.name})

  @tag scenario: "testing/FR-1292/S1"
  test "testing/FR-1292/S1 a cheap red skips the slow step and reports every cheap finding", %{
    marker: marker
  } do
    a = failing(["a: finding one", "a: finding two"])
    b = failing(["b: finding three"])

    results = Gates.run(gate(marker, a, b))

    refute File.exists?(marker)
    refute_received {:started, "slow"}

    assert statuses(results) == [
             {"a", :failed, []},
             {"b", :failed, []},
             {"slow", :blocked, ["a", "b"]}
           ]

    assert length(findings(results)) == 3
    assert Gates.summary(results) =~ ~r/slow\s+skipped, a, b failed/
    error = assert_raise Mix.Error, fn -> Gates.report("precommit", results) end
    assert error.message =~ "2 failed, 1 skipped"
  end

  @tag scenario: "testing/FR-1292/S2"
  test "testing/FR-1292/S2 a green cheap tier lets the other steps run after it", %{
    marker: marker
  } do
    results =
      Gates.run(gate(marker, fn _ -> :ok end, fn _ -> :ok end, true),
        changed: ["a.txt"],
        planner: fn "b", _paths -> :skip end,
        on_result: landed(self())
      )

    assert statuses(results) == [{"a", :ok, []}, {"b", :unaffected, []}, {"slow", :warned, []}]
    assert [_, _, %{message: "late"}] = results
    assert File.read!(marker) == "started"
    assert before?(events(), {:landed, "a"}, {:started, "slow"})
  end

  @tag scenario: "testing/FR-1292/S3"
  test "testing/FR-1292/S3 GATEHOUSE_TIERS=off runs the slow step beside the cheap ones", %{
    marker: marker
  } do
    Config.put_scoped(:env, %{"GATEHOUSE_TIERS" => "off"})
    parent = self()

    # Each cheap step fails only once `slow` has started, so the run ends
    # only if `slow` runs beside them.
    relay = spawn_link(fn -> relay([], false) end)

    beside = fn findings ->
      fn _ ->
        send(relay, {:cheap, self()})

        receive do
          :slow_started -> {:error, Enum.join(findings, "\n")}
        after
          10_000 -> {:error, "slow did not start beside it"}
        end
      end
    end

    steps = gate(marker, beside.(["a: finding one"]), beside.(["b: finding two"]), true, relay)

    results = Gates.run(steps, on_result: landed(parent))

    assert statuses(results) == [{"a", :failed, []}, {"b", :failed, []}, {"slow", :warned, []}]
    assert length(findings(results)) == 2
    assert [_, _, %{message: "late"}] = results
    assert before?(events(), {:started, "slow"}, {:landed, "a"})
  end

  @tag subject: "Gatehouse.Gates/tier-keeps-declared-needs"
  test "a cheap step that needs a step outside the tier keeps it first, and the order stays acyclic" do
    steps = [
      step("compile", fn _ -> :ok end, []),
      step("format", fn _ -> {:error, "a: finding one"} end, tier: :cheap, needs: ["compile"]),
      step("lint", fn _ -> :ok end, needs: ["compile"])
    ]

    assert Gates.waits(steps) == %{
             "compile" => [],
             "format" => ["compile"],
             "lint" => ["compile", "format"]
           }

    assert statuses(Gates.run(steps)) == [
             {"compile", :ok, []},
             {"format", :failed, []},
             {"lint", :blocked, ["format"]}
           ]
  end

  # Tells both cheap steps once `slow` has started.
  defp relay([_, _] = pids, true), do: Enum.each(pids, &send(&1, :slow_started))

  defp relay(pids, slow?) do
    receive do
      {:cheap, pid} -> relay([pid | pids], slow?)
      :slow_started -> relay(pids, true)
    end
  end
end
