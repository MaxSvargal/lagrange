defmodule Gatehouse.OpenSpec.MetricLine do
  @moduledoc """
  A draft created on or after `openspec: [metric_from:]` declares the metric
  it moves as `metric: NAME lower|higher` in its `.openspec.yaml`
  (`verification/FR-1380`). An older draft, a change that is not a draft,
  and a tree with no `metric_from` are not judged.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Metadata, Tree}

  @line ~r/\A[a-z][a-z0-9_]* (lower|higher)\z/

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    case from(settings) do
      {:error, message} ->
        [%Finding{rule: "metric_line", file: ".gatehouse.exs", message: message}]

      _from ->
        tree = Tree.load(root, settings)

        for change <- tree.changes, message = problem(change, settings) do
          %Finding{
            rule: "metric_line",
            file: Path.join(change.dir, ".openspec.yaml"),
            message: "#{change.id}: #{message}"
          }
        end
    end
  end

  @doc """
  Why `change` fails its metric line under `settings`, or nil when it
  passes or is not judged.
  """
  @spec problem(map(), keyword()) :: String.t() | nil
  def problem(change, settings) do
    with {:ok, %Date{} = from} <- from(settings),
         "draft" <- Metadata.text(change.metadata, "status"),
         {:ok, created} <- Date.from_iso8601(to_string(Metadata.text(change.metadata, "created"))),
         true <- Date.compare(created, from) != :lt do
      judge(Metadata.text(change.metadata, "metric"), from)
    else
      _ -> nil
    end
  end

  defp judge(nil, from),
    do:
      "no `metric:` line in .openspec.yaml; a draft created on or after #{from} declares `metric: NAME lower|higher`"

  defp judge(metric, _from) do
    unless Regex.match?(@line, metric),
      do: "`metric: #{metric}` is not `NAME lower|higher` with NAME matching [a-z][a-z0-9_]*"
  end

  defp from(settings) do
    case Keyword.get(settings, :metric_from) do
      nil ->
        {:ok, nil}

      value ->
        case Date.from_iso8601(to_string(value)) do
          {:ok, date} ->
            {:ok, date}

          {:error, _} ->
            {:error,
             "openspec: [metric_from: #{inspect(value)}] is not a date YYYY-MM-DD; no draft's metric line is judged until it is"}
        end
    end
  end
end
