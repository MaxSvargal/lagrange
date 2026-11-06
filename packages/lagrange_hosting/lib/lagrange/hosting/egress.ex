defmodule Lagrange.Hosting.Egress do
  @moduledoc """
  What a project's application may reach: the environment's defaults plus the
  project's `Lagrange.Hosting.NetworkGrant`s.

  The environment row's `network_allowlist` is read here and never written.
  `AshSandbox` refuses to change it while a sandbox is live, and grants have to
  change exactly then, so they live in their own rows and are composed at
  every start (`Lagrange.Hosting.Provision.provision_compute/3`).
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Hosting.NetworkGrant
  alias Lagrange.Hosting.SandboxRecord

  @doc """
  The environment's `network_allowlist` followed by its project's grants, as
  `ExSandbox.Egress.Allowlist` entries, unparsed: `Allowlist.parse/2` is the
  caller's, so a start refuses a bad entry the same way whichever list it
  came from.

  An environment with no `project_id` (a bare map in a test) has no grants.
  """
  @spec allowed_for(map()) :: [ExSandbox.Egress.Allowlist.entry() | :public]
  def allowed_for(environment) do
    defaults = Map.get(environment, :network_allowlist) || []
    Enum.uniq(defaults ++ grant_entries(Map.get(environment, :project_id)))
  end

  @doc """
  `entries` parsed against the host's own addresses: the destinations a
  sandbox may reach, or the refusal (`platform/FR-133`). Refuses rather than
  filters, so a start with one bad entry starts nothing;
  `Lagrange.Hosting.allowlist_refusal_message/1` reads the refusal.
  """
  @spec parse([ExSandbox.Egress.Allowlist.entry()] | nil) ::
          {:ok, [ExSandbox.Egress.Allowlist.entry()]}
          | {:error, ExSandbox.Egress.Allowlist.error()}
  def parse(entries),
    do: ExSandbox.Egress.Allowlist.parse(entries, ExSandbox.Egress.HostAliases.detect())

  @doc """
  Whether the environment's mechanism enforces egress, which is whether it
  exports `update_egress/2`. Docker does not: its application reaches every
  host, and the grants are kept for when it runs on a mechanism that does.
  """
  @spec enforced?(%{target_stack: atom()}) :: boolean()
  def enforced?(%{target_stack: stack}) do
    case Lagrange.Hosting.Registry.fetch(stack) do
      {:ok, mechanism} ->
        Code.ensure_loaded?(mechanism) and function_exported?(mechanism, :update_egress, 2)

      {:error, _unknown} ->
        false
    end
  end

  @doc """
  Pushes `allowed_for(environment)` to every running sandbox of the
  environment, through `ExSandbox.update_egress/4`, so a grant or
  a revoke reaches the application without a restart.

  `{:error, :egress_not_enforced}` when the mechanism has no live policy to
  replace: Docker, or a Beam sandbox started with an empty list. The grants
  are kept either way and apply at the next start, so the caller logs this
  rather than retrying. Any other error is the first push that failed.
  """
  @spec apply(%{id: term(), target_stack: atom()}) ::
          :ok | {:error, :egress_not_enforced} | {:error, term()}
  def apply(%{target_stack: stack} = environment) do
    with {:ok, mechanism} <- Lagrange.Hosting.Registry.fetch(stack) do
      entries = allowed_for(environment)

      environment.id
      |> running_records()
      |> Enum.map(&push(mechanism, &1, entries))
      |> Enum.find(:ok, &(&1 != :ok))
    end
  end

  defp running_records(environment_id) do
    SandboxRecord
    |> Ash.Query.filter(environment_ref == ^to_string(environment_id) and state == :running)
    |> Ash.read!(authorize?: false)
  end

  defp push(mechanism, record, entries) do
    case ExSandbox.update_egress(mechanism, SandboxRecord.to_sandbox(record), entries) do
      {:ok, _sandbox} -> :ok
      {:error, :no_live_policy} -> {:error, :egress_not_enforced}
      {:error, _reason} = error -> error
    end
  end

  defp grant_entries(nil), do: []

  defp grant_entries(project_ref) do
    project_ref
    |> Lagrange.Hosting.list_network_grants!(authorize?: false)
    |> Enum.map(&NetworkGrant.entry/1)
  end
end
