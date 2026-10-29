defmodule Lagrange.Hosting.Deployment.Effects do
  @moduledoc """
  Payloads and conditions of `Lagrange.Hosting.Deployment`'s declared effects
  (`platform/FR-021`, `sandbox/FR-245`).
  """

  @doc "Whether the deployment has gone live."
  @spec live?(map()) :: boolean()
  def live?(deployment), do: deployment.state == :live

  @doc "The environment the deployment went live in."
  @spec environment(map()) :: map()
  def environment(deployment),
    do: %{"id" => deployment.id, "environment_ref" => deployment.environment_ref}

  defmodule RegisterPaymentWebhook do
    @moduledoc "Queues the payment webhook's registration once a production deployment is live."
    @behaviour Lagrange.Resource.Effect

    alias Lagrange.Hosting.Workers.RegisterPaymentWebhook

    @impl true
    def run(%{"environment_ref" => environment_ref}, _context) do
      case Lagrange.Hosting.get_environment(environment_ref, authorize?: false) do
        {:ok, %{purpose: :production, project_id: project_id}} when is_binary(project_id) ->
          RegisterPaymentWebhook.enqueue(project_id)

        {:ok, _not_production} ->
          :ok

        {:error, reason} ->
          {:error, reason}
      end
    end
  end
end
