defmodule Lagrange.Loop.StoppedRules do
  @moduledoc """
  The gate rules whose red stopped a coder in the product's last closed
  tasks, each with its one-line fix, for the coder brief (`coding-loop/FR-1983`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Event

  @doc "Up to `max` lines `STEP: FIX` from the red task gates of the last `tasks` tasks of `root`."
  @spec recent(Path.t(), pos_integer(), pos_integer()) :: [String.t()]
  def recent(root, tasks \\ 20, max \\ 8) do
    reds =
      Event
      |> Ash.Query.filter(
        repo_root == ^root and kind == "gate_run" and not is_nil(data[:task]) and
          data[:outcome] != "green"
      )
      |> Ash.Query.sort(seq: :desc)
      |> Ash.Query.limit(400)
      |> Ash.read!()

    last = reds |> Enum.map(&{&1.change, &1.data["task"]}) |> Enum.uniq() |> Enum.take(tasks)

    reds
    |> Enum.filter(&({&1.change, &1.data["task"]} in last))
    |> Enum.flat_map(&(&1.data["findings"] || []))
    |> Enum.map(&line/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.frequencies()
    |> Enum.sort_by(fn {line, n} -> {-n, line} end)
    |> Enum.take(max)
    |> Enum.map(&elem(&1, 0))
  end

  defp line(%{"owner" => owner}) when owner in ["person", :person], do: nil

  defp line(%{"step" => step} = f) when is_binary(step) do
    fix = f["fix"] || f["message"]
    if is_binary(fix), do: "#{step}: #{fix |> String.split("\n") |> hd() |> String.slice(0, 160)}"
  end

  defp line(_finding), do: nil
end
