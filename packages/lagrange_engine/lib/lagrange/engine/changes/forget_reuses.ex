defmodule Lagrange.Engine.Changes.ForgetReuses do
  @moduledoc "Forgets every reuse of a forgotten artifact in its transaction (`agents/FR-408`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Engine.Artifact

  @impl Ash.Resource.Change
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, artifact ->
      Artifact
      |> Ash.Query.filter(
        tenant_id == ^artifact.tenant_id and reused_from_id == ^artifact.id and
          is_nil(forgotten_at)
      )
      |> Ash.read!(authorize?: false)
      |> Enum.each(fn reuse ->
        reuse
        |> Ash.Changeset.for_update(:forget, %{}, authorize?: false)
        |> Ash.update!(authorize?: false)
      end)

      {:ok, artifact}
    end)
  end
end
