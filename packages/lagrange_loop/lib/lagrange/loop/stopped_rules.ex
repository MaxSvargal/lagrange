defmodule Lagrange.Loop.StoppedRules do
  @moduledoc """
  The gate rules whose red stopped a coder in the product's last closed
  tasks, each quoting its latest finding with its whole fix, for the coder
  brief (`coding-loop/FR-1983`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Progress
  alias Lagrange.Loop.Store.Event

  @quote_chars 300

  @doc "Up to `max` entries `STEP: FILE:LINE MESSAGE` and `fix: FIX` from the red task gates of the last `tasks` tasks of `root`."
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
    |> Enum.flat_map(&rule/1)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.sort_by(fn {rule, found} -> {-length(found), rule} end)
    |> Enum.take(max)
    |> Enum.map(fn {{step, fix}, [latest | _]} -> line(step, fix, latest) end)
  end

  defp rule(%{"owner" => owner}) when owner in ["person", :person], do: []

  defp rule(%{"step" => step} = f) when is_binary(step) do
    case f["fix"] || f["message"] do
      fix when is_binary(fix) -> [{{step, first_line(fix)}, f}]
      _ -> []
    end
  end

  defp rule(_finding), do: []

  defp line(step, fix, finding) do
    place = Enum.join(Enum.reject([finding["file"], finding["line"]], &is_nil/1), ":")
    quote = String.trim("#{place} #{first_line(finding["message"])}")

    if quote in ["", fix],
      do: "#{step}: #{fix}",
      else: "#{step}: #{Progress.cut(quote, @quote_chars)}\n  fix: #{fix}"
  end

  defp first_line(text) when is_binary(text), do: text |> String.split("\n") |> hd()
  defp first_line(_text), do: ""
end
