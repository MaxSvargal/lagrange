defmodule Lagrange.Accounts.Notification.InApp do
  @moduledoc """
  The in-app channel adapter (`accounts/FR-087`): keeps a notification as an
  entry in the recipient's inbox, `Lagrange.Accounts.InboxEntry`. A product
  declares it with `channel :in_app, adapter: #{inspect(__MODULE__)}`; it
  needs no linked address, so every member has it.

  The entry's title is `title:` (the messenger text when absent), its body
  the `text:` given, its case key `case:` and its action `action:`.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Accounts.Notification.Channel

  require Logger

  alias Lagrange.Accounts.InboxEntry

  @impl Lagrange.Accounts.Notification.Channel
  def address(user_id), do: {:ok, user_id}

  @impl Lagrange.Accounts.Notification.Channel
  def deliver(%{address: user_id, text: text}, description, opts \\ []) do
    case Keyword.fetch(opts, :recipient) do
      {:ok, %{tenant_id: tenant_id, subject: subject} = recipient} ->
        keep(tenant_id, %{
          user_id: user_id,
          subject: subject,
          subject_ref: recipient |> Map.get(:subject_ref) |> ref(),
          case_key: opts[:case],
          title: opts[:title] || text,
          body: opts[:text],
          action: opts[:action]
        })
        |> report(description)

      _no_recipient ->
        report({:error, :no_recipient}, description)
    end
  end

  # The platform's write: no person may call `keep`, so the adapter writes
  # without an actor.
  defp keep(tenant_id, attrs) do
    InboxEntry
    |> Ash.Changeset.for_create(:keep, attrs, tenant: tenant_id, authorize?: false)
    |> Ash.create()
  end

  defp ref(nil), do: nil
  defp ref(ref), do: to_string(ref)

  defp report({:ok, _entry}, _description), do: :ok

  defp report({:error, reason}, description) do
    Logger.warning("in-app notification #{description} not kept: #{inspect(reason)}")
    :ok
  end
end
