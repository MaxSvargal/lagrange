defmodule Lagrange.Loop.StandTuningTest do
  # protects: coding-loop/FR-2192 a tuned setting is reverted on its first breach and kept after N runs
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.HealthPass
  alias Lagrange.Loop.Stand.Tuning
  alias Lagrange.Loop.Store.{Event, Loop, Setting}

  require Ash.Query

  @tag scenario: "coding-loop/FR-2192/S1"
  test "a run past the guard restores the old value and raises the finding", %{dir: dir} do
    Ash.create!(Setting, %{key: "coder_effort", value: "high"}, action: :put)
    {:ok, _} = Tuning.open(dir, "coder_effort", "low", "sendbacks_per_change<=0.5")
    assert setting("coder_effort") == "low"

    run!(dir, "low", 2)

    keys =
      Enum.map(HealthPass.findings(log: Path.join(dir, "decisions.tsv"), units: nil), & &1.key)

    assert "tuning:coder_effort" in keys
    assert setting("coder_effort") == "high"
    assert [%{data: %{"runs" => 1}}] = of_kind("tuning_reverted")
  end

  @tag scenario: "coding-loop/FR-2192/S2"
  test "N runs within the guard keep the value", %{dir: dir} do
    {:ok, _} = Tuning.open(dir, "coder_effort", "low", "sendbacks_per_change<=0.5", 3)

    for _ <- 1..2, do: run!(dir, "low", 0)
    assert Tuning.check() == []

    run!(dir, "low", 0)
    assert [%{kind: "tuning_kept", data: %{"runs" => 3}}] = Tuning.check()
    assert setting("coder_effort") == "low"
    assert Tuning.findings() == []
  end

  @tag scenario: "coding-loop/FR-2192/S1"
  test "a run that works and lands nothing breaches a per-landed guard", %{dir: dir} do
    Ash.create!(Setting, %{key: "coder_effort", value: "high"}, action: :put)
    {:ok, _} = Tuning.open(dir, "coder_effort", "low", "usd_per_landed_task<=1.0")

    loop = Ash.create!(Loop, %{repo_root: dir, changes: ["c"], base: "main"}, action: :start)
    event!(loop, "turn", %{"role" => "coder", "model" => "opus", "effort" => "low"})
    Ash.update!(loop, %{outcome: :stalled}, action: :finish)

    assert [%{kind: "tuning_reverted"}] = Tuning.check()
    assert setting("coder_effort") == "high"
  end

  defp run!(root, effort, sendbacks) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main"}, action: :start)
    event!(loop, "turn", %{"role" => "coder", "model" => "opus", "effort" => effort})
    for _ <- 1..sendbacks//1, do: event!(loop, "reviewed", %{"verdict" => "send_back"})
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

  defp setting(key) do
    case Setting |> Ash.Query.filter(key == ^key) |> Ash.read_one!() do
      nil -> nil
      s -> s.value
    end
  end

  defp of_kind(kind), do: Event |> Ash.Query.filter(kind == ^kind) |> Ash.read!()
end
