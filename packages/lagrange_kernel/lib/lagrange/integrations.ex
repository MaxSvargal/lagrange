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
  platform's directions are `:sms` and `:mail`, delivered to, and `:payments`
  and `:sign_in`, used by call; a product adds its own with
  `direction :name, adapter: MyApp.Direction`. An organization's members
  connect, check and pause connections through this domain's code
  interfaces; platform and product code sends through `deliver/4` and calls
  a provider through `use/4`.
  """
  @moduledoc tier: :public
  use Lagrange.Domain,
    ash: [otp_app: :lagrange_kernel],
    boundary: [check: [in: false, out: false]]

  require Ash.Query
  require Logger

  alias Lagrange.Integrations.{Connection, Context, Directions, Failure, Inputs, Receipt}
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
    %Direction{name: :mail, adapter: Directions.Mail},
    %Direction{name: :payments, use: :call},
    %Direction{name: :sign_in, use: :call}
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
         :ok <- used(direction, :deliver),
         :ok <- validate(direction, message),
         {:ok, context} <- Inputs.context(connection, adapter, reference) do
      context |> adapter.deliver(message) |> record(connection)
    end
  end

  @doc """
  Calls `fun` with the adapter and the `Lagrange.Integrations.Context` of
  organization `tenant_id`'s connection in `direction`, a direction used by
  call such as `:payments` or `:sign_in` (`platform/FR-362`): `connection:`
  when given, else the organization's default active connection. The
  connection is found and refused as `deliver/4` finds and refuses it, the
  credentials are revealed only for this call, and every request `fun`
  makes through the context is logged masked. `fun`'s answer is returned;
  an `{:error, %Failure{}}` answer counts toward the connection's pause
  (`platform/FR-293`). `reference:` names the call in the exchange log.
  """
  @spec use(Ash.UUID.t(), atom(), (module(), Context.t() -> result), keyword()) ::
          result | {:error, Failure.t() | :no_connection | :paused}
        when result: term()
  def use(tenant_id, direction, fun, opts \\ [])
      when is_binary(tenant_id) and is_atom(direction) and is_function(fun, 2) do
    with :ok <- used(direction, :call),
         {:ok, connection} <- connection(tenant_id, direction, opts[:connection]),
         :ok <- usable(connection),
         {:ok, adapter} <- adapter(connection.provider),
         {:ok, context} <- Inputs.context(connection, adapter, opts[:reference]) do
      adapter |> fun.(context) |> record(connection)
    end
  end

  @doc """
  The needs of organization `tenant_id` that no active connection meets,
  each with the declared providers that would meet it (`platform/FR-363`).
  A need is `%{direction:, features:, currency:}`; a provider meets it when
  its adapter's `features/0` hold every feature asked and, for a currency,
  its `currencies/0` are `:any` or include it. A met need answers nothing.
  """
  @spec missing(Ash.UUID.t(), [map()]) :: [%{need: map(), offered: [atom()]}]
  def missing(tenant_id, needs) when is_binary(tenant_id) and is_list(needs) do
    for need <- needs,
        offered = meeting(need),
        not met?(tenant_id, need.direction, offered),
        do: %{need: need, offered: offered}
  end

  defp meeting(need) do
    for provider <- Declaration.providers(need.direction),
        meets?(provider.adapter, need),
        do: provider.name
  end

  defp met?(tenant_id, direction, providers) do
    query =
      Connection
      |> Ash.Query.filter(direction == ^direction and state == :active and provider in ^providers)
      |> Ash.Query.limit(1)

    match?({:ok, _connection}, one(query, tenant_id))
  end

  defp meets?(adapter, need) do
    Code.ensure_loaded?(adapter)
    features = stated(adapter, :features, [])

    Enum.all?(Map.get(need, :features, []), &(&1 in features)) and
      currency?(stated(adapter, :currencies, []), Map.get(need, :currency))
  end

  defp currency?(_currencies, nil), do: true
  defp currency?(:any, _currency), do: true

  defp currency?(currencies, currency),
    do: String.upcase(to_string(currency)) in Enum.map(currencies, &String.upcase/1)

  defp stated(adapter, callback, default) do
    if function_exported?(adapter, callback, 0), do: apply(adapter, callback, []), else: default
  end

  defp used(direction, how) do
    case {Declaration.call?(direction), how} do
      {true, :call} ->
        :ok

      {false, :deliver} ->
        :ok

      {true, :deliver} ->
        {:error,
         %Failure{
           reason: "direction #{inspect(direction)} is used by call, not delivered to",
           permanent?: true
         }}

      {false, :call} ->
        {:error,
         %Failure{
           reason: "direction #{inspect(direction)} is delivered to, not used by call",
           permanent?: true
         }}
    end
  end

  # `platform/FR-293`: a success resets the count of failures in a row; a
  # failure adds one atomically and pauses the connection at the limit, or
  # at once when a person must act. Recording never changes the answer.
  defp record({:ok, _receipt} = answer, %Connection{failure_count: 0}), do: answer

  defp record({:ok, _receipt} = answer, connection) do
    connection |> write(:record_success, %{}) |> report(connection)
    answer
  end

  defp record({:error, %Failure{} = failure} = answer, connection) do
    with {:ok, counted} <- write(connection, :record_failure, %{}),
         true <- failure.needs_person? or counted.failure_count >= failure_limit() do
      counted
      |> write(:pause_failing, %{reason: pause_reason(failure, counted)})
      |> report(connection)
    else
      false -> :ok
      error -> report(error, connection)
    end

    answer
  end

  defp record(answer, _connection), do: answer

  defp write(connection, action, arguments) do
    connection
    |> Ash.Changeset.for_update(action, arguments,
      tenant: connection.tenant_id,
      authorize?: false
    )
    |> Ash.update()
  end

  defp pause_reason(%Failure{needs_person?: true, reason: reason}, _counted), do: reason

  defp pause_reason(%Failure{reason: reason}, counted),
    do: "#{counted.failure_count} deliveries failed in a row, the last: #{reason}"

  defp report({:ok, _connection}, _connection_before), do: :ok

  defp report(error, connection) do
    Logger.warning(
      "connection #{connection.id} could not record a delivery's outcome: #{inspect(error)}"
    )
  end

  @doc """
  The failures in a row that pause a connection (`platform/FR-293`):
  `config :lagrange_kernel, Lagrange.Integrations, failure_limit:`, 5 by
  default.
  """
  @spec failure_limit() :: pos_integer()
  def failure_limit,
    do: Lagrange.Config.get_env(:lagrange_kernel, __MODULE__, [])[:failure_limit] || 5

  @doc """
  Whether organization `tenant_id` has an active default connection for
  `direction`, so `deliver/4` without `connection:` can send
  (`accounts/FR-093`). One indexed read.
  """
  @spec deliverable?(Ash.UUID.t(), atom()) :: boolean()
  def deliverable?(tenant_id, direction) when is_binary(tenant_id) and is_atom(direction),
    do: match?({:ok, _connection}, connection(tenant_id, direction, nil))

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
