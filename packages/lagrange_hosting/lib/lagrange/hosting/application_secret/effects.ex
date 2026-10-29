defmodule Lagrange.Hosting.ApplicationSecret.Effects do
  @moduledoc """
  Keys, payloads and conditions of `Lagrange.Hosting.ApplicationSecret`'s
  declared effects (`platform/FR-021`, `sandbox/FR-245`).
  """

  @payment_secrets [LagrangePayments.secret_key_name(), LagrangePayments.webhook_secret_name()]

  @doc "One key per write: the row's id and a fresh v7 UUID."
  @spec write_key(map()) :: String.t()
  def write_key(row), do: "#{row.id}/#{Ash.UUIDv7.generate()}"

  @doc "The project the secret belongs to."
  @spec project(map()) :: map()
  def project(secret), do: %{"id" => secret.id, "project_ref" => secret.project_ref}

  @doc "Whether the secret is one the payment webhook depends on."
  @spec payment_secret?(map()) :: boolean()
  def payment_secret?(secret), do: secret.name in @payment_secrets

  defmodule RefreshWorkspaces do
    @moduledoc "Queues the rewrite of the project's workspaces."
    @behaviour Lagrange.Resource.Effect

    alias Lagrange.Hosting.Workers.InstallApplicationSecretsWorker

    @impl true
    def run(%{"project_ref" => project_ref}, _context),
      do: InstallApplicationSecretsWorker.enqueue(project_ref)
  end

  defmodule RegisterPaymentWebhook do
    @moduledoc "Queues the registration of the project's payment webhook."
    @behaviour Lagrange.Resource.Effect

    alias Lagrange.Hosting.Workers.RegisterPaymentWebhook

    @impl true
    def run(%{"project_ref" => project_ref}, _context),
      do: %{"project_ref" => project_ref} |> RegisterPaymentWebhook.new() |> Oban.insert()
  end
end
