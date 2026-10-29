defmodule Lagrange.Hosting.ApplicationSecret.Validations.NotASetting do
  @moduledoc "Refuses a secret under a name the project holds as a setting (`sandbox/FR-242`)."
  use Ash.Resource.Validation

  alias Lagrange.Hosting.ApplicationSetting

  require Ash.Query

  @impl true
  def validate(changeset, _opts, _context) do
    project_ref = Ash.Changeset.get_attribute(changeset, :project_ref)
    name = Ash.Changeset.get_attribute(changeset, :name)

    setting? =
      ApplicationSetting
      |> Ash.Query.filter(project_ref == ^project_ref and name == ^name)
      |> Ash.exists?(authorize?: false)

    if setting?,
      do: {:error, field: :name, message: "#{name} is already a setting of this project"},
      else: :ok
  end
end
