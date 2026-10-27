defmodule Lagrange.Engine.Prompt.Changes.Validate do
  @moduledoc """
  Refuses a prompt version `Lagrange.Engine.Prompt.Publish` finds a problem
  with, before any version is written (`agents/FR-280/S2`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Prompt.Publish

  @impl true
  def change(changeset, _opts, _context) do
    get = &Ash.Changeset.get_attribute(changeset, &1)

    get.(:subject)
    |> Publish.problems(get.(:identity), get.(:methods))
    |> Enum.reduce(changeset, fn {field, message}, acc ->
      Ash.Changeset.add_error(acc, field: field, message: message)
    end)
  end
end
