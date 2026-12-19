defmodule Lagrange.Loop.HarnessClass do
  @moduledoc """
  The class of a red train run (`coding-loop/FR-1590`): `harness` when every
  failure is an ExUnit timeout or a `DBConnection` checkout error, over at
  least 3 shards and 5 test files, while the seat's memory pressure
  (`full avg60`) over the run's last 10 minutes reached the
  `loop: [health: [harness_pressure:]]` bound or was not read, and for a
  VM-ceiling halt at the seat's share (`coding-loop/FR-10398`); `real` otherwise.
  `Lagrange.Loop.Verdict` decides; `judge/3` turns the class
  into the queue's act: a first harness red is rerun once, a harness rerun is
  held for a person, a real red goes to the culprit search.

  A run is a map with `"failures"` (each with `"file"`, `"shard"` and
  `"message"`), `"exit"`, `"output"` (the lines that carry a ceiling halt),
  `"ended_at"` and `"rerun_of"`. A pressure reading is
  `%{"at" => iso8601, "full_avg60" => percent}`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Verdict

  @bound 30
  @window_s 600

  @type act :: {:rerun | :hold | :search, String.t()}

  @doc """
  `{class, evidence}` of `run` under `readings`, the class
  `Lagrange.Loop.Verdict.classify/1` gives it; `opts[:harness_pressure]` is the bound in
  percent.
  """
  @spec evidence(map(), [map()], keyword()) :: {String.t(), String.t()}
  def evidence(run, readings, opts \\ []) do
    bound = opts[:harness_pressure] || @bound
    failures = run["failures"] || []
    shards = failures |> Enum.map(& &1["shard"]) |> Enum.uniq() |> length()
    files = failures |> Enum.map(& &1["file"]) |> Enum.uniq() |> length()
    pressure = pressure(readings, run["ended_at"])

    counts =
      "#{length(failures)} failures over #{files} files in #{shards} shards, " <>
        "full avg60 #{format(pressure)} against #{bound}%"

    verdict =
      Verdict.classify(%{
        exit: run["exit"],
        log: "#{run["output"]}",
        failures: failures,
        pressure: pressure,
        bound: bound
      })

    case verdict do
      {:code, cause} ->
        {"real", "#{cause}; #{counts}"}

      {_harness, "oom-137"} ->
        {"harness", "a VM-ceiling halt (exit 137) at the seat's share; #{counts}"}

      {_harness, cause} ->
        {"harness", "#{cause}: #{counts}"}
    end
  end

  @doc """
  The queue's act on `run`: `:search` for a real red, `:rerun` for a first
  harness red (its entries stay queued) and `:hold` for a harness red of a
  rerun, never a third run.
  """
  @spec judge(map(), [map()], keyword()) :: act()
  def judge(run, readings, opts \\ []) do
    case evidence(run, readings, opts) do
      {"real", evidence} ->
        {:search, evidence}

      {"harness", evidence} ->
        if run["rerun_of"] in [nil, ""],
          do: {:rerun, evidence},
          else: {:hold, "a rerun ended harness again: " <> evidence}
    end
  end

  defp pressure(readings, ended_at) do
    readings
    |> Enum.filter(&within?(&1["at"], ended_at))
    |> Enum.map(& &1["full_avg60"])
    |> Enum.filter(&is_number/1)
    |> Enum.max(fn -> nil end)
  end

  defp within?(_at, nil), do: true

  defp within?(at, ended_at) do
    with {:ok, at, _} <- DateTime.from_iso8601("#{at}"),
         {:ok, ended, _} <- DateTime.from_iso8601("#{ended_at}") do
      age = DateTime.diff(ended, at)
      age >= 0 and age <= @window_s
    else
      _ -> false
    end
  end

  defp format(nil), do: "unread"
  defp format(value), do: "#{value}%"
end
