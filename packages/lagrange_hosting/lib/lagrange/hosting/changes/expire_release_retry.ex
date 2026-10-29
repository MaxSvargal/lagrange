defmodule Lagrange.Hosting.Changes.ExpireReleaseRetry do
  @moduledoc "Makes a pending release retry due now, leaving a stopped one stopped."
  use Ash.Resource.Change

  @impl true
  def change(%{data: %{release_retry_at: nil}} = changeset, _opts, _context), do: changeset

  def change(changeset, _opts, _context) do
    due = DateTime.add(DateTime.utc_now(), -1, :second)
    Ash.Changeset.change_attribute(changeset, :release_retry_at, due)
  end
end
