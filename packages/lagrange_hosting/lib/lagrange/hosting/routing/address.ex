defmodule Lagrange.Hosting.Routing.Address do
  @moduledoc """
  An environment's platform address: allocated once, then read.

  `allocate/2` is the only function that decides an environment's hostname,
  called once from provisioning's last step. Every other consumer reads the
  stored registration instead of recomputing it, so all readers agree.

  The qualifier depends on the environment's `purpose` (`:development`,
  `:staging`, `:production`). A `:development` hostname carries a digest of the
  environment id, since many development environments can share one project and
  a project-level digest would collide across them.
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Hosting.Routing.Allocate
  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname
  alias Lagrange.Hosting.Routing.Derive
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.Routing.Label
  alias Lagrange.Hosting.Routing.Targets

  @doc """
  The hostname an environment is to be addressed on, allocating its project's
  label if the project holds none.

  Requires `:base_domain` in `opts` or in `:lagrange_hosting, Lagrange.Hosting.Routing` configuration;
  there is no default.

  Called only from provisioning. A caller that wants to report an
  environment's address should use the reader instead.

  An environment that already holds a derived address is left alone: answers
  `{:already_addressed, hostname}` without allocating anything, since a
  certificate may already be issued for that hostname and a link to it may
  already be held. The hostname's shape is never inspected — holding a derived
  registration is the whole test.

  Returns a distinct `{:already_addressed, hostname}` rather than
  `{:ok, hostname}` so a caller can tell "register this" apart from "nothing
  to register" and avoid re-attaching a hostname that is already attached.
  """
  @spec allocate(map(), keyword()) ::
          {:ok, String.t()} | {:already_addressed, String.t()} | {:error, term()}
  def allocate(environment, opts \\ [])

  def allocate(%{id: environment_id} = environment, opts) do
    case for_environment(environment_id, opts) do
      {:ok, existing} -> {:already_addressed, existing}
      {:error, :no_derived_address} -> allocate_new(environment, environment_id, opts)
      {:error, _unreadable} -> allocate_new(environment, environment_id, opts)
    end
  end

  def allocate(other, _opts), do: {:error, {:not_an_environment, other}}

  defp allocate_new(environment, environment_id, opts) do
    with {:ok, base} <- Derive.base_domain(opts),
         {:ok, project} <- project(environment, opts),
         {:ok, purpose} <- purpose(environment, opts),
         {:ok, label} <- label(project, environment, opts) do
      hostname =
        NormalizeHostname.normalize(qualify(label, purpose, environment_id) <> "." <> base)

      case NormalizeHostname.validate(hostname, :derived) do
        :ok -> {:ok, hostname}
        {:error, message} -> {:error, {:invalid_derived_hostname, hostname, message}}
      end
    end
  end

  @doc """
  The hostname an environment answers on, as recorded.

  The one reader: every consumer that reports an environment's platform
  address calls this, including the custom-domain proof and the Studio
  settings surface. Recomputing it instead can produce a plausible hostname
  that is simply not the one the environment answers on.

  Answers `{:error, :no_derived_address}` for an environment whose
  provisioning never reached this step.
  """
  @spec for_environment(Ash.UUID.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def for_environment(environment_id, opts \\ []) when is_binary(environment_id) do
    with {:ok, addresses} <- for_environments([environment_id], opts) do
      Map.fetch!(addresses, environment_id)
    end
  end

  @doc """
  `for_environment/2` for several environments in one read: a map from each id
  in `environment_ids` to what `for_environment/2` would answer for it.
  """
  @spec for_environments([Ash.UUID.t()], keyword()) ::
          {:ok, %{Ash.UUID.t() => {:ok, String.t()} | {:error, :no_derived_address}}}
          | {:error, term()}
  def for_environments(environment_ids, opts \\ []) when is_list(environment_ids) do
    query =
      DomainRegistration
      |> Ash.Query.for_read(:for_environments, %{environment_ids: environment_ids})
      |> Ash.Query.filter(kind == :derived)

    with {:ok, registrations} <- Ash.read(query, Keyword.put_new(opts, :authorize?, false)) do
      derived = Map.new(registrations, &{&1.environment_id, {:ok, &1.hostname}})
      {:ok, Map.new(environment_ids, &{&1, Map.get(derived, &1, {:error, :no_derived_address})})}
    end
  end

  defp label(project, environment, opts) do
    Allocate.allocate(
      %{
        id: project.id,
        name: project.name,
        tenant_id: tenant_id(environment, project)
      },
      Keyword.take(opts, [:actor, :tenant])
    )
  end

  defp qualify(label, :development, environment_id),
    do: Label.qualify_development(label, environment_id)

  defp qualify(label, purpose, _environment_id), do: Label.qualify(label, purpose)

  # ⚠️ Read from the database when absent, not defaulted: a hand-built map can
  # lack `:project`, and a failed match silently skips the address.
  defp project(%{project: %{id: _, name: _} = project}, _opts), do: {:ok, project}

  defp project(%{project_id: project_id}, opts) when not is_nil(project_id) do
    case Keyword.get(opts, :project) do
      %{id: _, name: _} = project ->
        {:ok, project}

      nil ->
        case Targets.project(project_id) do
          {:ok, project} -> {:ok, project}
          {:error, error} -> {:error, {:project_not_found, error}}
        end
    end
  end

  defp project(_environment, _opts), do: {:error, :project_not_determinable}

  defp purpose(%{purpose: purpose}, _opts) when purpose in [:development, :staging, :production],
    do: {:ok, purpose}

  defp purpose(%{id: id}, opts) do
    case Keyword.get(opts, :purpose) do
      purpose when purpose in [:development, :staging, :production] ->
        {:ok, purpose}

      nil ->
        case Targets.purpose(id) do
          {:ok, purpose} -> {:ok, purpose}
          {:error, error} -> {:error, {:environment_not_found, error}}
        end
    end
  end

  # The provisioning map carries the tenant as `owner_ref`; the environment
  # resource carries none and its project is the owner. Both spellings reach the
  # same tenant.
  defp tenant_id(%{owner_ref: owner_ref}, _project) when not is_nil(owner_ref),
    do: to_string(owner_ref)

  defp tenant_id(_environment, %{owner_ref: owner_ref}) when not is_nil(owner_ref),
    do: to_string(owner_ref)

  defp tenant_id(_environment, _project), do: nil
end
