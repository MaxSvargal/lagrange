defmodule Lagrange.Engine.Changes.SettleMessage do
  @moduledoc """
  Settles the sentence a destination record came from, in the transaction
  that decided its fate.

      change({Lagrange.Engine.Changes.SettleMessage, fate: :delivered})

  On the destination's action, so settling is a property of delivering rather than
  of each caller.

  Inside the transaction, and it fails the write, unlike
  `Lagrange.Engine.Changes.AbandonDirectives`: the fate is what the surface reads a
  sentence's outcome from, and a directive stamped delivered beside a message
  still `pending` would be a second authority. A message already at the fate is
  left alone, so a retry is not refused.

  A record with no `message_id` (a run the platform starts, a revision a test
  opens) is left alone.

  `settled_by:` names the one caller a reserved move of `Lagrange.Engine.Message`'s
  `:settle` belongs to:

      change({Lagrange.Engine.Changes.SettleMessage, fate: :handed_back, settled_by: :withdraw})

  `authorize?: false`: the destination's own policy already decided the caller
  may make this write, and a stage worker carries no scope to ask again with.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Message

  @impl true
  def change(changeset, opts, _context) do
    fate = Keyword.fetch!(opts, :fate)
    settled_by = Keyword.get(opts, :settled_by)

    Ash.Changeset.after_action(changeset, fn _changeset, record ->
      case settle(record.message_id, fate, settled_by) do
        :ok -> {:ok, record}
        {:error, error} -> {:error, error}
      end
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  defp settle(nil, _fate, _settled_by), do: :ok

  defp settle(message_id, fate, settled_by) do
    with {:ok, message} <- Ash.get(Message, message_id, authorize?: false) do
      move(message, fate, settled_by)
    end
  end

  defp move(%Message{fate: fate}, fate, _settled_by), do: :ok

  defp move(message, fate, settled_by) do
    case Lagrange.Engine.settle_message(message, fate,
           authorize?: false,
           context: %{settled_by: settled_by}
         ) do
      {:ok, _settled} -> :ok
      {:error, error} -> {:error, error}
    end
  end
end
