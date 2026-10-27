defmodule Lagrange.Engine.ProjectPlan.Revise do
  @moduledoc """
  `ProjectPlan.:revise`: normalise, number, and write only a plan that
  differs from the project's latest (`agents/FR-271/S2`).

  Two writers racing for the same number meet the `:unique_revision`
  identity; the loser reads the new latest and tries once more, so neither
  revision is lost.
  """
  @moduledoc tier: :internal
  use Ash.Resource.ManualCreate

  alias Lagrange.Engine.ProjectPlan
  alias Lagrange.Engine.ProjectPlan.Shape

  @impl true
  def create(changeset, _opts, _context) do
    attrs = Map.take(changeset.attributes, [:tenant_id, :project_id, :reason, :run_id, :basis])
    {content, dropped} = Shape.normalise(Ash.Changeset.get_attribute(changeset, :content))
    dropped = (Ash.Changeset.get_attribute(changeset, :dropped) || []) ++ dropped

    planned =
      Map.merge(attrs, %{content: content, dropped: dropped, digest: Shape.digest(content)})

    write(planned, 2)
  end

  defp write(planned, tries) do
    latest = latest(planned.project_id)

    if latest && latest.digest == planned.digest do
      {:ok, latest}
    else
      revision = if latest, do: latest.revision + 1, else: 1

      ProjectPlan
      |> Ash.Changeset.for_create(:write, Map.put(planned, :revision, revision),
        authorize?: false
      )
      |> Ash.create(authorize?: false)
      |> case do
        {:ok, written} -> {:ok, written}
        {:error, _taken} when tries > 1 -> write(planned, tries - 1)
        {:error, error} -> {:error, error}
      end
    end
  end

  defp latest(project_id) do
    ProjectPlan
    |> Ash.Query.for_read(:latest, %{project_id: project_id}, authorize?: false)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, latest} -> latest
      {:error, _error} -> nil
    end
  end
end
