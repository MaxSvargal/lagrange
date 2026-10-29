defmodule Lagrange.Accounts.User.Changes.NoteFirstConfirmation do
  @moduledoc """
  Marks the record a confirming action returns when that action is what first
  confirmed the address (`accounts/FR-034`).

  Read from the record the action started with: an auto-confirming action
  writes `confirmed_at` on every run, so the returned record cannot say it.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(%{data: %{confirmed_at: nil}} = changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, user ->
      {:ok, Ash.Resource.put_metadata(user, :first_confirmation?, true)}
    end)
  end

  def change(changeset, _opts, _context), do: changeset

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}
end
