defmodule Lagrange.Hosting.Mail.Release do
  @moduledoc """
  Lets held mail leave (`sandbox/FR-1566`): oldest first while the month's cap
  has room, and marks mail held for 7 days `expired`. Runs every minute from
  the extension's crontab, so a month's turn or a raised cap releases mail at
  once.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :hosting_mail, max_attempts: 1, unique: [period: 30]

  alias Lagrange.Engine.Clock
  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.Mail
  alias Lagrange.Hosting.Mail.Outcome
  alias Lagrange.Hosting.Mail.Submission

  @expires_after_seconds 7 * 86_400

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    now = Clock.now()

    Outcome
    |> Ash.Query.for_read(:held)
    |> Ash.read!(actor: Actor.platform())
    |> Enum.group_by(& &1.project_ref)
    |> Enum.each(fn {project_ref, rows} -> release(project_ref, rows, now) end)
  end

  defp release(project_ref, [%{owner_ref: owner_ref} | _] = rows, now) do
    cap = Mail.cap(project_ref, owner_ref)
    sent = Mail.sent_this_month(project_ref, owner_ref, now)

    Enum.reduce(rows, sent, fn row, sent ->
      cond do
        DateTime.diff(now, row.at) >= @expires_after_seconds ->
          settle(row, :expired, "held for 7 days", nil)
          sent

        sent >= cap ->
          sent

        true ->
          leave(row, now)
          sent + 1
      end
    end)
  end

  defp leave(row, now) do
    %{"from" => from, "recipients" => recipients, "raw" => raw} = Jason.decode!(row.held_message)
    raw = Base.decode64!(raw)

    case Submission.forward(from, recipients, raw, now) do
      {:sent, at} -> settle(row, :sent, nil, at)
      {:refused, reason} -> settle(row, :refused, reason, nil)
      {:failed, reason} -> settle(row, :failed, reason, nil)
    end
  end

  defp settle(row, outcome, reason, sent_at) do
    row
    |> Ash.Changeset.for_update(:settle, %{outcome: outcome, reason: reason, sent_at: sent_at},
      actor: Actor.platform()
    )
    |> Ash.update!()
  end
end
