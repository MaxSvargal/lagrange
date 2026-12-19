defmodule Lagrange.Loop.Store.Hold.Bound do
  @moduledoc """
  The `until` of a hold placed without one (`coding-loop/FR-10326`): the time
  a `lifts: "itself at ISO"` names, else a day for a hold that lifts itself
  and a week for one a person or a command lifts.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @itself 24 * 3600
  @person 7 * 24 * 3600

  @impl true
  def change(changeset, _opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :until) do
      nil ->
        lifts = Ash.Changeset.get_attribute(changeset, :lifts) || ""
        Ash.Changeset.force_change_attribute(changeset, :until, until(lifts, DateTime.utc_now()))

      _ ->
        changeset
    end
  end

  @doc "The bound of a hold that `lifts` placed at `now`."
  @spec until(String.t(), DateTime.t()) :: DateTime.t()
  def until("itself at " <> iso = lifts, now) do
    case DateTime.from_iso8601(iso) do
      {:ok, at, _} -> at
      _ -> until(String.replace_prefix(lifts, "itself at ", "itself "), now)
    end
  end

  def until("itself" <> _, now), do: DateTime.add(now, @itself)
  def until(_lifts, now), do: DateTime.add(now, @person)
end
