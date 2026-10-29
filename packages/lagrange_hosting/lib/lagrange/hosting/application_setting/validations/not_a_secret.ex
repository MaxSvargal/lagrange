defmodule Lagrange.Hosting.ApplicationSetting.Validations.NotASecret do
  @moduledoc "Refuses a setting under a name the project holds as a secret (`sandbox/FR-242/S2`)."
  use Ash.Resource.Validation

  alias Lagrange.Hosting.ApplicationSecret

  require Ash.Query

  @impl true
  def validate(changeset, _opts, _context) do
    project_ref = Ash.Changeset.get_attribute(changeset, :project_ref)
    name = Ash.Changeset.get_attribute(changeset, :name)

    secret? =
      ApplicationSecret
      |> Ash.Query.filter(project_ref == ^project_ref and name == ^name)
      |> Ash.exists?(authorize?: false)

    if secret?,
      do: {:error, field: :name, message: "#{name} is already a secret of this project"},
      else: :ok
  end
end
