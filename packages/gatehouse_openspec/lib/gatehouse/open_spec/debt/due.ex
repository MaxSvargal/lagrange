defmodule Gatehouse.OpenSpec.Debt.Due do
  @moduledoc """
  The due debt (`testing/FR-1441`): the expired entries and, while the
  count is over the budget, the costliest of the rest, ranked by cost
  against the dearest entry of their metric, until the rest fits.
  `write/3` writes them as one draft change, `pay-the-debt-due-<date>`,
  with `priority: 0` and one task per entry.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Debt.Report

  @doc "The due entries of `report`, expired first."
  @spec list(Report.t()) :: [Gatehouse.OpenSpec.Debt.entry()]
  def list(%{expired: expired, entries: entries, budget: budget}) do
    expired_ids = MapSet.new(expired, & &1.id)
    rest = Enum.reject(entries, &MapSet.member?(expired_ids, &1.id))
    over = if budget, do: max(length(rest) - budget, 0), else: 0

    expired ++ Enum.take(costliest(rest), over)
  end

  defp costliest(entries) do
    dearest =
      Enum.reduce(entries, %{}, fn e, acc ->
        Map.update(acc, e.metric, e.cost, &max(&1, e.cost))
      end)

    Enum.sort_by(entries, &{share(&1.cost, dearest[&1.metric]), &1.cost}, :desc)
  end

  defp share(_cost, 0), do: 0.0
  defp share(cost, dearest), do: cost / dearest

  @doc """
  Writes `due` as the draft `pay-the-debt-due-<date>` under the changes of
  `root`, over a draft of the same date; returns its path, or nil when
  nothing is due.
  """
  @spec write(Path.t(), [Gatehouse.OpenSpec.Debt.entry()], Date.t()) :: Path.t() | nil
  def write(_root, [], _today), do: nil

  def write(root, due, today) do
    dir =
      Path.join([
        root,
        Gatehouse.OpenSpec.settings(root)[:root],
        "changes",
        "pay-the-debt-due-#{today}"
      ])

    File.mkdir_p!(dir)

    File.write!(
      Path.join(dir, ".openspec.yaml"),
      "created: #{today}\nstatus: draft\npriority: 0\norigin: debt\nlevel: process\n"
    )

    File.write!(Path.join(dir, "proposal.md"), proposal(due, today))
    File.write!(Path.join(dir, "tasks.md"), tasks(due))
    dir
  end

  defp proposal(due, today) do
    """
    ## Why

    On #{today} the debt ledger (`testing/FR-1441`, `mix gatehouse.debt due`) holds #{length(due)} due entries: each expired, or among the costliest while the ledger is over its budget.

    ## What Changes

    #{Enum.map_join(due, "\n", &("- Pay " <> Report.line(&1)))}
    """
  end

  defp tasks(due) do
    lines =
      due
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {e, i} ->
        closing = if e.closing, do: "; closing change #{e.closing}", else: ""
        "- [ ] 1.#{i} Pay the #{e.origin} entry at `#{e.where}`#{closing}: #{e.what}"
      end)

    "## 1. Pay the due debt\n\n" <> lines <> "\n"
  end
end
