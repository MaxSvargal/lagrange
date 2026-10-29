defmodule Lagrange.Hosting.Changes.Detach do
  @moduledoc """
  Detaches a holder once: a released attachment's sandbox is due to the sweep
  at once, a kept one has nothing left to release. Detaching again changes
  nothing.
  """
  use Ash.Resource.Change

  @impl true
  def change(%{data: %{detached_at: %DateTime{}}} = changeset, _opts, _context), do: changeset

  def change(changeset, _opts, _context) do
    now = Ash.Changeset.get_argument(changeset, :at) || DateTime.utc_now()
    changeset = Ash.Changeset.change_attribute(changeset, :detached_at, now)

    if Ash.Changeset.get_argument(changeset, :release?) do
      Ash.Changeset.change_attribute(changeset, :release_retry_at, now)
    else
      Ash.Changeset.change_attribute(changeset, :released_at, now)
    end
  end
end
