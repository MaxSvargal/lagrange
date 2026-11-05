defmodule Lagrange.Operators.Commands do
  @moduledoc """
  What the operator commands do and print, shared by the release
  (`create_operator/1` and its siblings) and the mix tasks
  (`mix lagrange.operators.create` and its siblings), so the two cannot drift.

  Each takes an email and nothing else, and returns `{:ok, line}` or
  `{:error, line}`. The caller prints the line to stdout or stderr, and exits
  non-zero on `:error`. No credential passes through: the create and enable
  lines carry a single-use enrollment link on the admin origin, and the
  operator sets a password and a second factor there.
  """
  @moduledoc tier: :public

  alias Lagrange.Operators

  @doc "Provisions the house tenant when there is none."
  @spec ensure_house_tenant() :: {:ok, String.t()} | {:error, String.t()}
  def ensure_house_tenant do
    case Lagrange.Tenancy.provision_house_tenant(authorize?: false) do
      {:ok, house} -> {:ok, "operators -- the house tenant is #{house.id}"}
      {:error, error} -> {:error, "operators -- no house tenant: #{Exception.message(error)}"}
    end
  end

  @doc """
  Gives every operator that has none its studio account, and puts back the
  house-tenant membership of one that lost it (`operators/FR-016`).
  Idempotent: an operator with an account keeps it, and a second run
  changes nothing.
  """
  @spec backfill_studio_accounts() :: {:ok, String.t()} | {:error, String.t()}
  def backfill_studio_accounts do
    case Operators.list_operators(authorize?: false) do
      {:ok, operators} ->
        operators
        |> Enum.map(&{&1, Operators.studio_account(&1)})
        |> Enum.split_with(fn {_operator, result} -> match?({:ok, _}, result) end)
        |> case do
          {done, []} ->
            {:ok,
             "operators -- #{length(done)} operators each have a studio account" <> restored(done)}

          {_done, failed} ->
            emails = Enum.map_join(failed, ", ", fn {operator, _} -> operator.email end)
            {:error, "operators -- no studio account for #{emails}"}
        end

      {:error, error} ->
        {:error, "operators -- the operators could not be read: #{Exception.message(error)}"}
    end
  end

  defp restored(done) do
    case Enum.count(done, fn {_operator, {:ok, account}} -> account.__metadata__[:restored?] end) do
      0 -> ""
      count -> "; restored the house membership of #{count}"
    end
  end

  @doc "Creates an operator and returns its enrollment link."
  @spec create(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def create(email) do
    with {:ok, operator} <- create_operator(email),
         {:ok, link} <- enrollment_link(operator) do
      {:ok, "operators -- created #{email}. Enrollment link (single use, 24 hours): #{link}"}
    end
  end

  @doc "Disables an operator: every session is revoked at once."
  @spec disable(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def disable(email) do
    with {:ok, operator} <- fetch(email),
         {:ok, _operator} <- act(operator, &Operators.disable_operator/2, "disabled") do
      {:ok, "operators -- #{email} is disabled; every session is signed out"}
    end
  end

  @doc """
  Re-enables an operator and returns a new enrollment link. The password, the
  second factor and every session the operator had are gone, so the link is
  also how a lost second factor is replaced (`operators/FR-015`).
  """
  @spec enable(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def enable(email) do
    with {:ok, operator} <- fetch(email),
         {:ok, operator} <- act(operator, &Operators.enable_operator/2, "enabled"),
         {:ok, link} <- enrollment_link(operator) do
      {:ok,
       "operators -- #{email} is enabled; the old password and authenticator no longer work. " <>
         "Enrollment link (single use, 24 hours): #{link}"}
    end
  end

  @doc """
  Lets an operator publish agent profiles, tier bindings and plan caps
  (`admin-console/FR-023`). Audited as the operator's own act.
  """
  @spec grant_agent_configuration(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def grant_agent_configuration(email) do
    with {:ok, operator} <- fetch(email),
         {:ok, _operator} <-
           act(operator, &Operators.grant_agent_configuration/2, "granted agent configuration") do
      {:ok, "operators -- #{email} may now configure agents"}
    end
  end

  @doc "Takes the agent-configuration permission away from an operator."
  @spec revoke_agent_configuration(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def revoke_agent_configuration(email) do
    with {:ok, operator} <- fetch(email),
         {:ok, _operator} <-
           act(operator, &Operators.revoke_agent_configuration/2, "revoked agent configuration") do
      {:ok, "operators -- #{email} may no longer configure agents"}
    end
  end

  @doc """
  The admin origin's enrollment URL for `token`. The origin is
  `config :lagrange_kernel, :admin_base_url`, else `admin.` on the identity base URL's host.
  """
  @spec enrollment_url(String.t()) :: String.t()
  def enrollment_url(token) do
    admin_base_url()
    |> URI.parse()
    |> URI.append_path("/enroll")
    |> URI.append_query(URI.encode_query(%{"token" => token}))
    |> URI.to_string()
  end

  defp admin_base_url do
    Lagrange.Config.get_env(:lagrange_kernel, :admin_base_url) ||
      "https://admin." <> URI.parse(Lagrange.Accounts.IdentityUrl.base_url()).host
  end

  defp create_operator(email) do
    case Operators.create_operator(email, authorize?: false) do
      {:ok, operator} ->
        {:ok, operator}

      {:error, error} ->
        if taken?(error),
          do: {:error, "operators -- an operator is already registered as #{email}"},
          else: {:error, "operators -- #{email} was not created: #{Exception.message(error)}"}
    end
  end

  defp taken?(%Ash.Error.Invalid{errors: errors}),
    do: Enum.any?(errors, &match?(%Ash.Error.Changes.InvalidAttribute{field: :email}, &1))

  defp taken?(_error), do: false

  defp fetch(email) do
    case Operators.get_operator_by_email(email, authorize?: false) do
      {:ok, operator} -> {:ok, operator}
      {:error, _not_found} -> {:error, "operators -- no operator is registered as #{email}"}
    end
  end

  defp act(operator, action, done) do
    case action.(operator, authorize?: false) do
      {:ok, operator} ->
        {:ok, operator}

      {:error, error} ->
        {:error, "operators -- #{operator.email} was not #{done}: #{Exception.message(error)}"}
    end
  end

  defp enrollment_link(operator) do
    case Operators.enrollment_token(operator) do
      {:ok, token} -> {:ok, enrollment_url(token)}
      :error -> {:error, "operators -- no enrollment link could be issued for #{operator.email}"}
    end
  end
end
