defmodule Lagrange.Loop.HarnessClass do
  @moduledoc """
  The class of a red train run (`coding-loop/FR-1590`): `harness` when every
  failure is an ExUnit timeout or a `DBConnection` checkout error, over at
  least 3 shards and 5 test files, while the seat's memory pressure
  (`full avg60`) over the run's last 10 minutes reached the
  `loop: [health: [harness_pressure:]]` bound; `real` otherwise, and always
  for a VM-ceiling halt (`verification/FR-1585`). `judge/3` turns the class
  into the queue's act: a first harness red is rerun once, a harness rerun is
  held for a person, a real red goes to the culprit search.

  A run is a map with `"failures"` (each with `"file"`, `"shard"` and
  `"message"`), `"exit"`, `"output"` (the lines that carry a ceiling halt),
  `"ended_at"` and `"rerun_of"`. A pressure reading is
  `%{"at" => iso8601, "full_avg60" => percent}`.
  """
  @moduledoc tier: :internal

  @bound 30
  @window_s 600
  @shards 3
  @files 5

  @timeout ~r/ExUnit\.TimeoutError|\btimed out after\b/
  @checkout ~r/DBConnection\.ConnectionError|could not checkout|connection not available/
  @ceiling ~r/over its ceiling of|FAILED \(vm ceiling/

  @type act :: {:rerun | :hold | :search, String.t()}

  @doc "`{class, evidence}` of `run` under `readings`; `opts[:harness_pressure]` is the bound in percent."
  @spec classify(map(), [map()], keyword()) :: {String.t(), String.t()}
  def classify(run, readings, opts \\ []) do
    bound = opts[:harness_pressure] || @bound
    failures = run["failures"] || []
    shards = failures |> Enum.map(& &1["shard"]) |> Enum.uniq() |> length()
    files = failures |> Enum.map(& &1["file"]) |> Enum.uniq() |> length()
    pressure = pressure(readings, run["ended_at"])
    other = Enum.reject(failures, &harness_failure?/1)

    counts =
      "#{length(failures)} failures over #{files} files in #{shards} shards, " <>
        "full avg60 #{format(pressure)} against #{bound}%"

    cond do
      ceiling?(run) ->
        {"real", "a VM-ceiling halt (exit 137) is a red of the tree; #{counts}"}

      failures == [] ->
        {"real", "no failure to read; #{counts}"}

      other != [] ->
        {"real",
         "#{length(other)} failures are neither timeouts nor checkout errors " <>
           "(#{Enum.map_join(other, ", ", & &1["file"])}); #{counts}"}

      shards < @shards or files < @files ->
        {"real", "timeouts and checkout errors too narrow for a host fault; #{counts}"}

      not is_number(pressure) or pressure < bound ->
        {"real", "the seat was calm; #{counts}"}

      true ->
        {"harness", "memory thrash: #{counts}"}
    end
  end

  @doc """
  The queue's act on `run`: `:search` for a real red, `:rerun` for a first
  harness red (its entries stay queued) and `:hold` for a harness red of a
  rerun, never a third run.
  """
  @spec judge(map(), [map()], keyword()) :: act()
  def judge(run, readings, opts \\ []) do
    case classify(run, readings, opts) do
      {"real", evidence} ->
        {:search, evidence}

      {"harness", evidence} ->
        if run["rerun_of"] in [nil, ""],
          do: {:rerun, evidence},
          else: {:hold, "a rerun ended harness again: " <> evidence}
    end
  end

  defp harness_failure?(failure) do
    text = "#{failure["message"]}"
    Regex.match?(@timeout, text) or Regex.match?(@checkout, text)
  end

  defp ceiling?(run), do: run["exit"] == 137 and Regex.match?(@ceiling, "#{run["output"]}")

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
