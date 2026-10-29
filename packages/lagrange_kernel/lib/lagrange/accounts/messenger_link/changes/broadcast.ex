defmodule Lagrange.Accounts.MessengerLink.Changes.Broadcast do
  @moduledoc """
  Tells the person's open settings that a link changed, so they show it
  without a reload (`accounts/FR-040`). Subscribers use
  `Lagrange.Accounts.MessengerLink.topic/1`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.MessengerLink

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, link ->
      Phoenix.PubSub.broadcast(
        Lagrange.Platform.Config.pubsub(),
        MessengerLink.topic(link.user_id),
        {:messenger_link, link}
      )

      {:ok, link}
    end)
  end
end
