defmodule Lagrange.Accounts.Workers.NotifyMembershipWorker do
  @moduledoc """
  Mails the people who asked to be told that somebody joined their organization.

  The new member is excluded through `Notification.recipients/4`'s `:except`.
  No `unique`: `Lagrange.Accounts.Invitation` already refuses a second
  acceptance. `:member_joined` names no project, so `recipients/4` gets `nil`.
  """
  @moduledoc tier: :internal
  use Oban.Worker,
    queue: :notifications,
    # One attempt: a retry cannot know which recipients were already reached.
    max_attempts: 1

  alias Lagrange.Accounts.Notification
  alias Lagrange.Accounts.Notification.Senders.SendMemberJoinedEmail
  alias Lagrange.Accounts.User

  @doc """
  Asks for `user_id`'s arrival in `tenant_id` to be notified about.

  Called from inside the acceptance's transaction, so the job and the membership
  commit together.
  """
  @spec notify(Ash.UUID.t(), Ash.UUID.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def notify(tenant_id, user_id) when is_binary(tenant_id) and is_binary(user_id) do
    %{"tenant_id" => tenant_id, "user_id" => user_id}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"tenant_id" => tenant_id, "user_id" => user_id}}) do
    case Ash.get(User, user_id, authorize?: false) do
      {:ok, user} ->
        notify_recipients(tenant_id, user)

      {:error, reason} ->
        {:cancel, {:member_not_found, user_id, reason}}
    end
  end

  defp notify_recipients(tenant_id, member) do
    facts = %{tenant_id: tenant_id, member_email: to_string(member.email)}

    tenant_id
    |> Notification.recipients(:member_joined, nil, except: [member.id])
    |> Enum.each(&SendMemberJoinedEmail.deliver(&1, facts))

    :ok
  end
end
