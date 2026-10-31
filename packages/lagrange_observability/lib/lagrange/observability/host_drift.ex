defmodule Lagrange.Observability.HostDrift do
  @moduledoc """
  The host's drift summary (`deployment/FR-033`): reads the file the
  `lagrange-drift` timer writes and moves the `host.drift` alert, so a hand edit
  reaches the operators by role and task. It changes nothing on the host.
  """

  alias Lagrange.Observability.Alert
  alias Lagrange.Observability.Objectives

  @rule "host.drift"

  @type summary :: %{
          changed: non_neg_integer(),
          failed: non_neg_integer(),
          checked_at: String.t() | nil,
          findings: [map()]
        }

  @doc "The summary at `path`, or nil when the host has none or it is unreadable."
  @spec read(Path.t()) :: summary() | nil
  def read(path \\ path()) do
    with {:ok, body} <- File.read(path),
         {:ok, %{} = json} <- Jason.decode(body) do
      %{
        changed: count(json["changed"]),
        failed: count(json["failed"]),
        checked_at: json["checked_at"],
        findings: List.wrap(json["findings"])
      }
    else
      _ -> nil
    end
  end

  @doc "Fires `host.drift` while the summary shows a change or a failed read-back, resolves it after."
  @spec evaluate(keyword()) :: summary() | nil
  def evaluate(opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    case read(Keyword.get_lazy(opts, :path, &path/0)) do
      nil ->
        nil

      summary ->
        total = summary.changed + summary.failed

        alert =
          [authorize?: false] |> then(&Ash.read!(Alert, &1)) |> Enum.find(&(&1.rule == @rule))

        judged = %{rule: %{name: @rule}, firing?: total > 0, fast_burn: total / 1}

        Objectives.transition(alert, judged, now)
        summary
    end
  end

  defp path do
    Lagrange.Config.get_env(:lagrange_observability, :drift_path) ||
      "/var/lib/#{Lagrange.Config.product_slug()}/drift.json"
  end

  defp count(n) when is_integer(n) and n >= 0, do: n
  defp count(_), do: 0
end
