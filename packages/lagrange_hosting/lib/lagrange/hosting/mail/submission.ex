defmodule Lagrange.Hosting.Mail.Submission do
  @moduledoc """
  One message an application submitted (`sandbox/FR-1565`,
  `sandbox/FR-1566`, `sandbox/FR-1567`): sent from the project's sender,
  held when the month's cap is spent, and recorded as one outcome row.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Clock
  alias Lagrange.Hosting
  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.Mail
  alias Lagrange.Hosting.Mail.Relay
  alias Lagrange.Hosting.Mail.Sender

  @type answer :: {:ok, :sent | :held} | {:error, :refused | :failed, String.t()}

  @doc "Accepts `raw` for `project` from the envelope's recipients."
  @spec submit(struct(), [String.t()], binary()) :: answer()
  def submit(project, recipients, raw) do
    sender = Sender.resolve(project)
    raw = Sender.rewrite(raw, sender)
    now = Clock.now()
    cap = Mail.cap(project.id, project.owner_ref)

    if Mail.sent_this_month(project.id, project.owner_ref, now) >= cap do
      hold(project, sender, recipients, raw, now)
    else
      sender.address |> forward(recipients, raw, now) |> record(project, recipients, now)
    end
  end

  defp hold(project, sender, recipients, raw, now) do
    {:ok, _row} =
      Hosting.record_mail_outcome(
        %{
          project_ref: project.id,
          channel: :mail,
          outcome: :held,
          recipients: length(recipients),
          reason: "over the month's cap of #{Mail.cap(project.id, project.owner_ref)}",
          at: now,
          held_message:
            Jason.encode!(%{
              from: sender.address,
              recipients: recipients,
              raw: Base.encode64(raw)
            })
        },
        actor: Actor.platform()
      )

    {:ok, :held}
  end

  @doc false
  @spec forward(String.t(), [String.t()], binary(), DateTime.t()) ::
          {:sent, DateTime.t()} | {:refused, String.t()} | {:failed, String.t()}
  def forward(from, recipients, raw, now) do
    case Relay.deliver(from, recipients, raw) do
      {:ok, _receipt} -> {:sent, now}
      {:error, {:refused, code, text}} -> {:refused, reason(code, text)}
      {:error, {:unreachable, reason}} -> {:failed, inspect(reason)}
      {:error, other} -> {:failed, inspect(other)}
    end
  end

  defp record(verdict, project, recipients, now) do
    {outcome, reason, sent_at} =
      case verdict do
        {:sent, at} -> {:sent, nil, at}
        {:refused, reason} -> {:refused, reason, nil}
        {:failed, reason} -> {:failed, reason, nil}
      end

    {:ok, _row} =
      Hosting.record_mail_outcome(
        %{
          project_ref: project.id,
          channel: :mail,
          outcome: outcome,
          recipients: length(recipients),
          reason: reason,
          at: now,
          sent_at: sent_at
        },
        actor: Actor.platform()
      )

    case verdict do
      {:sent, _at} -> {:ok, :sent}
      {:refused, reason} -> {:error, :refused, reason}
      {:failed, reason} -> {:error, :failed, reason}
    end
  end

  defp reason(code, text) when is_integer(code), do: "#{code} #{text}"
  defp reason(_code, text), do: text
end
