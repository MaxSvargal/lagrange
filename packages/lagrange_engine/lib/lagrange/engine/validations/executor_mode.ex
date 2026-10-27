defmodule Lagrange.Engine.Validations.ExecutorMode do
  @moduledoc """
  A run admitted in `:replay` must carry `origin: :replay` (`agents/FR-421/S3`):
  a replay serves no person, so a person's run never replays. A run admitted
  in `:record` must belong to the house tenant (`agents/FR-420/S4`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context) do
    mode = Ash.Changeset.get_attribute(changeset, :executor_mode)
    origin = Ash.Changeset.get_attribute(changeset, :origin)

    cond do
      mode == :replay and origin != :replay ->
        {:error,
         field: :executor_mode,
         message: "a run replays only with origin :replay, not origin #{inspect(origin)}"}

      mode == :record and not house?(Ash.Changeset.get_attribute(changeset, :tenant_id)) ->
        {:error,
         field: :executor_mode, message: "a run is recorded only in the platform's house tenant"}

      true ->
        :ok
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp house?(nil), do: false

  defp house?(tenant_id),
    do: to_string(tenant_id) == to_string(Lagrange.Engine.Tenants.house_tenant_id())
end
