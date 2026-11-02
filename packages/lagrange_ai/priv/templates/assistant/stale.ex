defmodule MyApp.Assistant.Stale do
  @moduledoc """
  Clears a row's embedding when one of its searchable `fields` changes,
  so the next question embeds it again.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, opts, _context) do
    if Enum.any?(opts[:fields], &Ash.Changeset.changing_attribute?(changeset, &1)),
      do: Ash.Changeset.force_change_attribute(changeset, :embedding, nil),
      else: changeset
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}
end
