defmodule Lagrange.Hosting.Routing.Manage do
  @moduledoc """
  Attach, detach, and look up domain registrations. Listing them is
  `Lagrange.Hosting.Routing.list_domains/2`, a code-interface `define`.

  `:already_registered` is a translated unique-index violation, not a prior check.
  """

  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname
  alias Lagrange.Hosting.Routing.DomainRegistration

  @doc """
  Attaches `hostname` to an environment.

  Returns `{:error, :already_registered}` when the hostname belongs to
  another environment.
  """
  @spec attach_domain(map(), keyword()) ::
          {:ok, DomainRegistration.t()} | {:error, :already_registered | term()}
  def attach_domain(params, opts \\ []) do
    case Ash.create(DomainRegistration, params, [action: :attach] ++ opts) do
      {:ok, registration} -> {:ok, registration}
      {:error, error} -> {:error, translate(error)}
    end
  end

  @doc """
  Detaches a registration — stops routing and withdraws certificate
  authorization.

  The row is deleted rather than marked, so the hostname is immediately
  re-attachable. See `Lagrange.Hosting.Routing.Release` for where the history lives.
  """
  @spec detach_domain(DomainRegistration.t() | String.t(), keyword()) :: :ok | {:error, term()}
  def detach_domain(registration_or_id, opts \\ [])

  def detach_domain(%DomainRegistration{} = registration, opts) do
    case Ash.destroy(registration, opts) do
      :ok -> :ok
      {:ok, _} -> :ok
      {:error, error} -> {:error, error}
    end
  end

  def detach_domain(registration_id, opts) when is_binary(registration_id) do
    case Ash.get(DomainRegistration, registration_id, opts) do
      {:ok, registration} -> detach_domain(registration, opts)
      {:error, error} -> {:error, error}
    end
  end

  @doc """
  Looks a hostname up. Un-scoped by design — see
  `Lagrange.Hosting.Routing`'s moduledoc.
  """
  @spec lookup_hostname(String.t()) :: {:ok, DomainRegistration.t() | nil} | {:error, term()}
  def lookup_hostname(hostname) when is_binary(hostname) do
    DomainRegistration
    |> Ash.Query.for_read(:by_hostname, %{hostname: NormalizeHostname.normalize(hostname)})
    |> Ash.read_one(authorize?: false)
  end

  defp translate(%Ash.Error.Invalid{errors: errors} = error) do
    if Enum.any?(errors, &duplicate_hostname?/1), do: :already_registered, else: error
  end

  defp translate(error), do: error

  defp duplicate_hostname?(%Ash.Error.Changes.InvalidAttribute{
         field: :hostname,
         message: message
       }),
       do: message =~ "already been taken" or message =~ "unique"

  defp duplicate_hostname?(_), do: false
end
