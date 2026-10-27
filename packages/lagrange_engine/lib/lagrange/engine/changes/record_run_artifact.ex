defmodule Lagrange.Engine.Changes.RecordRunArtifact do
  @moduledoc """
  Records a run artifact inside the write's transaction, failing it on a
  fault (`agents/FR-540`). With no `type:` option it records the `content`
  argument as the `type` argument's artifact. With `type:` it runs that
  type's extract hook over the run and the action's arguments; a pipeline
  that does not declare `type` records nothing.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Artifacts

  @impl Ash.Resource.Change
  def change(changeset, opts, _context) do
    case Keyword.fetch(opts, :type) do
      {:ok, type} -> extracted(changeset, type)
      :error -> given(changeset)
    end
  end

  @impl Ash.Resource.Change
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  defp given(changeset) do
    type = Ash.Changeset.get_argument(changeset, :type)
    content = Ash.Changeset.get_argument(changeset, :content)

    Ash.Changeset.after_action(changeset, fn _changeset, run ->
      case Artifacts.record_content(run, type, content) do
        {:ok, _artifact} -> {:ok, run}
        {:error, reason} -> {:error, not_recorded(type, reason)}
      end
    end)
  end

  defp extracted(changeset, type) do
    Ash.Changeset.after_action(changeset, fn changeset, run ->
      source = Map.merge(run, changeset.arguments)

      with {:ok, _declaration} <- Artifacts.declaration(run, type),
           {:error, reason} <- Artifacts.record_durable(source, source, type) do
        {:error, not_recorded(type, reason)}
      else
        _recorded_or_undeclared -> {:ok, run}
      end
    end)
  end

  defp not_recorded(type, reason) do
    Ash.Error.Changes.InvalidChanges.exception(
      fields: [type],
      message: "the #{type} artifact was not recorded: #{inspect(reason)}"
    )
  end
end
