defmodule Lagrange.Loop.HealthPass.Steal do
  @moduledoc """
  The CPU time the provider takes, in the health pass
  (`coding-loop/FR-12422`): each pass keeps a reading in `steal-samples.tsv`
  of the collector's directory. Over `steal_percent` stolen in the last
  `steal_minutes` is the one finding `steal:HOST`, which names the hours.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Steal

  @doc "The finding of the host at `now`, kept in the directory `dir`, `nil` for none."
  @spec findings(Path.t() | nil, DateTime.t(), keyword()) :: [map()]
  def findings(nil, _now, _limits), do: []

  def findings(dir, now, limits) do
    file = Path.join(dir, "steal-samples.tsv")
    readings = Steal.note(file, now)
    minutes = limits[:steal_minutes]
    until = DateTime.to_unix(now) - minutes * 60

    with {at, _, _} = from <- readings |> Enum.filter(&(elem(&1, 0) <= until)) |> List.last(),
         share = Steal.percent(from, List.last(readings)),
         true <- share > limits[:steal_percent] do
      {:ok, host} = :inet.gethostname()

      [
        %{
          key: "steal:#{host}",
          cause:
            "the provider took #{share}% of the CPU time of #{host} over the last " <>
              "#{div(DateTime.to_unix(now) - at, 60)} min, over the bound of #{limits[:steal_percent]}%, " <>
              "and #{Steal.recent(readings) || share}% over the last ten: this is the provider's load, " <>
              "not ours; hours over the bound (UTC): #{hours(readings, limits[:steal_percent])}",
          evidence: "#{file}; the st column of `vmstat 5`",
          act:
            "send the hours to the provider and ask for a move to a host with free CPU; " <>
              "blame no slow gate of these hours on our own load"
        }
      ]
    else
      _ -> []
    end
  end

  defp hours(readings, bound) do
    hour = fn {at, _, _} -> div(at, 3600) end
    starts = Enum.dedup_by(readings, hour)

    over =
      for {from, to} <- Enum.zip(starts, tl(starts) ++ [List.last(readings)]),
          share = Steal.percent(from, to),
          share > bound,
          do:
            Calendar.strftime(DateTime.from_unix!(hour.(from) * 3600), "%Y-%m-%d %H:00") <>
              " #{share}%"

    if over == [], do: "none alone", else: Enum.join(over, ", ")
  end
end
