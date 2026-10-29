defmodule Lagrange.Tenancy.Changes.EmitLifecycleTelemetry do
  @moduledoc """
  Emits a telemetry event for a tenant lifecycle transition.

  Every event carries the tenant id and `actor_id`, since a discard can remove
  another account's stranded row. Emitted `after_action` so a failed transition
  is never reported.

  `actor_id` is `nil` when the transition had no actor (operator path, worker,
  migration). Only the id travels: an actor struct carries secrets.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, opts, context) do
    event = Keyword.fetch!(opts, :event)
    actor_id = actor_id(context.actor)

    Ash.Changeset.after_action(changeset, fn _changeset, tenant ->
      :telemetry.execute(
        [:lagrange, :tenancy, :transitioned],
        %{count: 1},
        %{
          event: event,
          tenant_id: tenant.id,
          state: tenant.state,
          actor_id: actor_id
        }
      )

      {:ok, tenant}
    end)
  end

  defp actor_id(%{id: id}), do: id
  defp actor_id(_actor), do: nil
end
