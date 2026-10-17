defmodule Axonn.Engine.Validations.ExecutorMode do
  @moduledoc """
  A run admitted in `:replay` must carry `origin: :replay` (`agents/FR-421/S3`):
  a replay serves no person, so a person's run never replays.
  """
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context) do
    mode = Ash.Changeset.get_attribute(changeset, :executor_mode)
    origin = Ash.Changeset.get_attribute(changeset, :origin)

    if mode == :replay and origin != :replay do
      {:error,
       field: :executor_mode,
       message: "a run replays only with origin :replay, not origin #{inspect(origin)}"}
    else
      :ok
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)
end
