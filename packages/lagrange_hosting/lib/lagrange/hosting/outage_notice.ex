defmodule Lagrange.Hosting.OutageNotice do
  @moduledoc """
  Tells the operators once about a site whose application has not answered
  for 30 minutes, and once when it answers again (`sandbox/FR-291`). Each
  notice is an operator alert and an operation record, so a
  notice is never sent twice for one outage. The back notice is not a
  standing condition, so `settle/1` resolves it once its mail and chat
  post have gone out.
  """
  require Ash.Query

  alias Lagrange.Hosting.OperationLog
  alias Lagrange.Hosting.OperationRecord

  @after_minutes 30
  @back_minutes 10
  @notified "outage_notified"
  @resolved "outage_resolved"

  @doc "After a failed start of an outage that began at `first_down_at`."
  @spec failed(struct(), DateTime.t(), String.t() | nil) :: :ok
  def failed(record, first_down_at, last_failure) do
    now = DateTime.utc_now()
    minutes = DateTime.diff(now, first_down_at, :minute)

    if minutes >= @after_minutes and not notified_since?(record, first_down_at) do
      host = hostname(record)
      resolve(firing("site.back: #{host}"), now)

      Lagrange.Observability.fire_alert!(
        %{
          rule: "site.down: #{host}, down #{minutes} min, last failure: #{last_failure}",
          burn: minutes * 1.0,
          fired_at: now
        },
        authorize?: false
      )

      write(record, @notified)
    end

    :ok
  end

  @doc "After `record`'s application answered."
  @spec recovered(struct()) :: :ok
  def recovered(record) do
    if latest_outage(record) == @notified do
      now = DateTime.utc_now()
      host = hostname(record)
      resolve(firing("site.down: #{host},"), now)

      Lagrange.Observability.fire_alert!(%{rule: "site.back: #{host}", fired_at: now},
        authorize?: false
      )

      write(record, @resolved)
    end

    :ok
  end

  # Resolves each `site.back` alert fired @back_minutes or more before
  # `now`. The outbox delivers an alert's notice within seconds, and a
  # delivery that finds its alert resolved sends nothing, so the alert
  # stays firing until then.
  @doc false
  @spec settle(DateTime.t()) :: :ok
  def settle(now) do
    cutoff = DateTime.add(now, -@back_minutes, :minute)

    "site.back: "
    |> firing()
    |> Enum.filter(&DateTime.before?(&1.fired_at, cutoff))
    |> resolve(now)
  end

  defp notified_since?(record, since) do
    OperationRecord
    |> Ash.Query.filter(
      sandbox_ref == ^record.id and action == :start and failure_detail == @notified and
        occurred_at >= ^since
    )
    |> Ash.exists?(authorize?: false)
  end

  defp latest_outage(record) do
    OperationRecord
    |> Ash.Query.filter(
      sandbox_ref == ^record.id and action == :start and failure_detail in [@notified, @resolved]
    )
    |> Ash.Query.sort(occurred_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!(authorize?: false)
    |> case do
      [%{failure_detail: detail}] -> detail
      [] -> nil
    end
  end

  defp firing(prefix), do: Lagrange.Observability.firing_alerts!(prefix, authorize?: false)

  defp resolve(alerts, now) do
    Enum.each(
      alerts,
      &Lagrange.Observability.resolve_alert!(&1, %{resolved_at: now}, authorize?: false)
    )
  end

  defp hostname(record) do
    case Lagrange.Hosting.Routing.list_domains(record.environment_ref, authorize?: false) do
      {:ok, [%{hostname: hostname} | _rest]} -> hostname
      _none -> record.id
    end
  end

  defp write(record, detail) do
    OperationLog.record(
      :start,
      %{
        owner_ref: record.owner_ref,
        environment_ref: record.environment_ref,
        sandbox_ref: record.id,
        duration_ms: 0,
        occurred_at: DateTime.utc_now(),
        failure_detail: detail
      },
      :ok,
      & &1
    )

    Lagrange.Hosting.SiteFacts.changed(record)
  end
end
