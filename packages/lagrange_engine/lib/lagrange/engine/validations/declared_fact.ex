defmodule Lagrange.Engine.Validations.DeclaredFact do
  @moduledoc """
  Refuses a run fact whose type the run's pipeline and the engine do not
  declare, naming it and the declared ones (`agents/FR-540`). `kind:` is
  `:artifact` (the `type` argument) or `:attachment` (the `key` argument).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Engine.Artifacts
  alias Lagrange.Engine.Changes.RecordOnAttachment

  @impl true
  def validate(changeset, opts, _context) do
    {argument, declared} = declared(opts[:kind], changeset.data)
    given = Ash.Changeset.get_argument(changeset, argument)

    if given in declared,
      do: :ok,
      else:
        {:error,
         field: argument,
         value: given,
         message:
           "#{inspect(given)} is not a declared #{opts[:kind]} type; declared: " <>
             Enum.map_join(declared, ", ", &inspect/1)}
  end

  defp declared(:artifact, run), do: {:type, Artifacts.declared_types(run)}
  defp declared(:attachment, _run), do: {:key, RecordOnAttachment.keys()}
end
