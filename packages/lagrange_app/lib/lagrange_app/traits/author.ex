defmodule LagrangeApp.Traits.Author do
  @moduledoc "Names the person who wrote a row in its author field, on create (`design/FR-373`)."

  use Ash.Resource.Change

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def change(changeset, opts, context) do
    case LagrangeApp.Traits.by(context.actor) do
      nil ->
        changeset

      author ->
        Ash.Changeset.force_change_attribute(changeset, Keyword.fetch!(opts, :field), author)
    end
  end
end
