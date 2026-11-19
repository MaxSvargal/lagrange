defmodule Lagrange.Integrations do
  @moduledoc """
  An organization's connections to outside providers (`platform/FR-289` to
  `platform/FR-295`). A product declares the providers it offers in its
  product declaration:

      integrations do
        provider :smsc, direction: :sms, adapter: MyApp.Smsc
        provider :fake_sms, direction: :sms, adapter: Lagrange.Integrations.Providers.Stub, stub?: true
      end

  and writes one `Lagrange.Integrations.Provider` adapter per provider. The
  platform's directions are `:sms` and `:mail`; a product adds its own with
  `direction :name, adapter: MyApp.Direction`. An organization's members
  connect, check and pause connections through this domain's code
  interfaces; platform and product code sends through `deliver/4`.
  """
  @moduledoc tier: :public
  use Lagrange.Domain,
    ash: [otp_app: :lagrange_kernel],
    boundary: [check: [in: false, out: false]]

  require Ash.Query

  alias Lagrange.Integrations.{Connection, Directions, Failure, Inputs, Receipt}
  alias Lagrange.Product.{Declaration, Direction}

  resources do
    resource Connection do
      define(:create_connection, action: :create)
      define(:connections, action: :connections, args: [:tenant_id])
      define(:activate, action: :activate)
      define(:resume, action: :resume)
      define(:pause, action: :pause, args: [:reason])
      define(:archive, action: :archive)
      define(:update_settings, action: :update_settings, args: [:settings])
      define(:replace_credentials, action: :replace_credentials, args: [:credentials])
      define(:make_default, action: :make_default)
    end

    resource Lagrange.Integrations.ExchangeLogEntry do
      define(:exchanges_for_connection,
        action: :for_connection,
        args: [:tenant_id, :connection_id]
      )

      define(:exchanges_for_message, action: :for_message, args: [:tenant_id, :message_ref])
    end
  end

  @env Mix.env()
  @kernel_directions [
    %Direction{name: :sms, adapter: Directions.Sms},
    %Direction{name: :mail, adapter: Directions.Mail}
  ]

  @doc "The directions the platform declares itself."
  @spec kernel_directions() :: [Direction.t()]
  def kernel_directions, do: @kernel_directions

  @doc false
  @spec kernel_direction_names() :: [atom()]
  def kernel_direction_names, do: Enum.map(@kernel_directions, & &1.name)

  @doc """
  The environment the release runs in: the one the platform was compiled
  for, unless `config :lagrange_kernel, :release_env` says otherwise.
  """
  @spec release_env() :: atom()
  def release_env, do: Lagrange.Config.get_env(:lagrange_kernel, :release_env, @env)

  @doc "The providers offered for `direction`; stubs are left out in production (`platform/FR-289`)."
  @spec providers(atom()) :: [Lagrange.Product.Provider.t()]
  def providers(direction), do: Declaration.providers(direction)

  @doc """
  The adapter that serves provider `name`. A provider the product does not
  declare, or a stub in production, is a permanent failure (`platform/FR-289`):
  every delivery and check resolves its adapter here.
  """
  @spec adapter(atom()) :: {:ok, module()} | {:error, Failure.t()}
  def adapter(name) do
    case Declaration.provider(name) do
      nil ->
        {:error, %Failure{reason: "provider #{inspect(name)} is not declared", permanent?: true}}

      provider ->
        if Declaration.offered?(provider),
          do: {:ok, provider.adapter},
          else:
            {:error,
             %Failure{
               reason: "provider #{inspect(name)} is a stub, not used in production",
               permanent?: true
             }}
    end
  end

  @doc """
  Sends `message` in `direction` for organization `tenant_id` (`platform/FR-291`
  to `platform/FR-293`): through `connection:` when given, else the
  organization's default active connection for the direction. A connection
  of another organization, of another direction, or none at all is
  `:no_connection`; a paused one is `:paused`; a draft is refused as
  permanent. The message is validated by the direction's adapter and the
  credentials are revealed only for this call. `reference:` is the
  message's stable client id, generated when not given.
  """
  @spec deliver(Ash.UUID.t(), atom(), map(), keyword()) ::
          {:ok, Receipt.t()} | {:error, Failure.t() | :no_connection | :paused}
  def deliver(tenant_id, direction, message, opts \\ [])
      when is_binary(tenant_id) and is_atom(direction) and is_map(message) do
    reference = Keyword.get_lazy(opts, :reference, &Ash.UUIDv7.generate/0)

    with {:ok, connection} <- connection(tenant_id, direction, opts[:connection]),
         :ok <- usable(connection),
         {:ok, adapter} <- adapter(connection.provider),
         :ok <- validate(direction, message),
         {:ok, context} <- Inputs.context(connection, adapter, reference) do
      adapter.deliver(context, message)
    end
  end

  defp connection(tenant_id, direction, nil) do
    Connection
    |> Ash.Query.filter(direction == ^direction and default? == true and state == :active)
    |> one(tenant_id)
  end

  defp connection(tenant_id, direction, id) when is_binary(id) do
    case Ecto.UUID.cast(id) do
      {:ok, id} ->
        Connection
        |> Ash.Query.filter(id == ^id and direction == ^direction and state != :archived)
        |> one(tenant_id)

      :error ->
        {:error, :no_connection}
    end
  end

  defp one(query, tenant_id) do
    case Ash.read_one(query, tenant: tenant_id, authorize?: false) do
      {:ok, %Connection{} = connection} -> {:ok, connection}
      {:ok, nil} -> {:error, :no_connection}
      {:error, _error} -> {:error, :no_connection}
    end
  end

  defp usable(%Connection{state: :active}), do: :ok
  defp usable(%Connection{state: :paused}), do: {:error, :paused}

  defp usable(%Connection{state: state}),
    do: {:error, %Failure{reason: "the connection is #{state}, not active", permanent?: true}}

  defp validate(direction, message) do
    case Declaration.direction(direction) do
      nil ->
        {:error,
         %Failure{reason: "direction #{inspect(direction)} is not declared", permanent?: true}}

      adapter ->
        case adapter.validate(message) do
          :ok -> :ok
          {:error, reason} -> {:error, %Failure{reason: reason, permanent?: true}}
        end
    end
  end
end
