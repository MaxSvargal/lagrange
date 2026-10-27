defmodule Lagrange.Engine.ClientError.Changes.ShapeReport do
  @moduledoc """
  Bounds a report, fingerprints it and places it in its window.

  A value past its bound is cut and marked `truncated?`, never refused: the
  report is telemetry about a page that already failed, and refusing it would
  lose the one record of that failure.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.ClientError.ReportShape

  @impl true
  def change(changeset, _opts, _context) do
    {changeset, truncated?} =
      Enum.reduce(ReportShape.bounds(), {changeset, false}, fn {field, limit}, {acc, cut?} ->
        {value, cut} = ReportShape.bound(Ash.Changeset.get_attribute(acc, field), limit)
        {Ash.Changeset.force_change_attribute(acc, field, value), cut? or cut}
      end)

    now = Lagrange.Engine.Clock.now()
    source = Ash.Changeset.get_attribute(changeset, :source)
    message = Ash.Changeset.get_attribute(changeset, :message) || ""
    stack = Ash.Changeset.get_attribute(changeset, :stack)

    changeset
    |> Ash.Changeset.force_change_attributes(%{
      truncated?: truncated?,
      fingerprint: ReportShape.fingerprint(source || :studio, message, stack),
      window_start: ReportShape.window_start(now),
      first_seen_at: now,
      last_seen_at: now,
      count: Ash.Changeset.get_argument(changeset, :count),
      dropped_count: Ash.Changeset.get_argument(changeset, :dropped)
    })
  end
end
