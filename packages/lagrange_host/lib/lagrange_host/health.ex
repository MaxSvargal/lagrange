defmodule LagrangeHost.Health do
  @moduledoc """
  What `host.deploy` asks the serving release at the end of its window
  (`deployment/FR-223`): the sandbox records failed by a host cause, those starting past
  the start's hold, the firing operator alerts, and the published hostnames
  (`deployment/FR-311`). `priv/bin/host-health.sh` asks the serving slot's node and prints
  one JSON object; `sandboxes` and `published` are `null` when the release runs no hosting
  extension.
  """
  @moduledoc tier: :internal

  alias LagrangeHost.Report

  @doc "The host command that prints the counts, or with `list` the records or alerts behind one."
  @spec command(LagrangeHost.config(), String.t() | nil) :: [String.t()]
  def command(config, list \\ nil),
    do: LagrangeHost.host_command(config, :health) ++ List.wrap(list)

  @doc """
  The report items of the release's `output`; a failing item's next step is
  `lister.(list)`, the command that lists what it counted.
  """
  @spec items(String.t(), (String.t() -> String.t())) :: [Report.item()]
  def items(output, lister) do
    case answer(output) do
      {:ok, %{"sandboxes" => sandboxes, "alerts" => alerts}} when is_list(alerts) ->
        sandbox_items(sandboxes, lister) ++ [alert_item(alerts, lister)]

      _none ->
        [
          Report.item(
            "fail",
            "health",
            "the serving release gave no answer: #{String.trim(output)}",
            "mix host.status"
          )
        ]
    end
  end

  @doc """
  The published hostnames in the release's `output` (`deployment/FR-311`), `nil` when it
  runs no hosting extension or gave no answer.
  """
  @spec published(String.t()) :: [String.t()] | nil
  def published(output) do
    case answer(output) do
      {:ok, %{"published" => hostnames}} when is_list(hostnames) -> hostnames
      _none -> nil
    end
  end

  defp answer(output) do
    output
    |> String.split("\n")
    |> Enum.find_value(:error, fn line ->
      case JSON.decode(line) do
        {:ok, %{} = answer} -> {:ok, answer}
        _other -> nil
      end
    end)
  end

  defp sandbox_items(nil, _lister),
    do: [
      Report.item("warn", "sandboxes", "not read: the serving release runs no hosting extension")
    ]

  defp sandbox_items(%{"failed" => 0, "stuck" => 0}, _lister),
    do: [
      Report.item("ok", "sandboxes", "no record failed by a host cause or starting past the hold")
    ]

  defp sandbox_items(%{"failed" => failed, "stuck" => stuck}, lister) do
    [
      {failed, "sandboxes:failed", "failed by a host cause", "failed"},
      {stuck, "sandboxes:starting", "starting past the start's hold", "starting"}
    ]
    |> Enum.filter(fn {count, _, _, _} -> count > 0 end)
    |> Enum.map(fn {count, item, what, list} ->
      Report.item("fail", item, "#{count} sandbox #{records(count)} #{what}", lister.(list))
    end)
  end

  defp alert_item([], _lister), do: Report.item("ok", "alerts", "none firing")

  defp alert_item(rules, lister),
    do:
      Report.item(
        "fail",
        "alerts",
        "#{length(rules)} firing: #{Enum.join(rules, "; ")}",
        lister.("alerts")
      )

  defp records(1), do: "record"
  defp records(_count), do: "records"
end
