if Code.ensure_loaded?(PaymentProviders.Provider) do
  defmodule Lagrange.Integrations.Providers.Payments do
    @moduledoc """
    A `PaymentProviders.Provider` as a `:payments` connection's adapter
    (`platform/FR-362`): its credential fields are the connection's secrets,
    its features and currencies are the provider's answers, and `call/4` runs
    one of its functions with the connection's credentials, each request
    logged masked. `use Lagrange.Integrations.Providers.Payments, provider:
    PaymentProviders.Providers.Stripe` makes one adapter.

        Lagrange.Integrations.use(tenant_id, :payments, fn adapter, ctx ->
          adapter.call(ctx, :start, [order, return_url, key])
        end)
    """
    @moduledoc tier: :public

    alias Lagrange.Integrations.{Context, Failure}

    defmacro __using__(opts) do
      provider = Keyword.fetch!(opts, :provider)

      quote do
        @behaviour Lagrange.Integrations.Provider
        @provider unquote(provider)

        @doc "The `PaymentProviders.Provider` this adapter connects."
        @spec provider() :: module()
        def provider, do: @provider

        @impl true
        def settings_schema,
          do:
            if(
              Code.ensure_loaded?(@provider) and
                function_exported?(@provider, :settings_schema, 0),
              do: apply(@provider, :settings_schema, []),
              else: []
            )

        @impl true
        def secret_fields, do: @provider.credential_fields()

        @impl true
        def features, do: PaymentProviders.Provider.features(@provider)

        @impl true
        def currencies, do: @provider.currencies()

        @impl true
        def check(ctx), do: Lagrange.Integrations.Providers.Payments.check(@provider, ctx)

        @doc "Calls the provider's `function` with `args` under `ctx`'s credentials."
        @spec call(Context.t(), atom(), [term()]) :: term()
        def call(ctx, function, args),
          do: Lagrange.Integrations.Providers.Payments.call(@provider, ctx, function, args)

        @impl true
        def callback(ctx, conn, orders),
          do: Lagrange.Integrations.Providers.Payments.callback(@provider, ctx, conn, orders)
      end
    end

    @doc """
    Calls `provider`'s `function` with `args` and `ctx`'s settings and
    credentials as its options, never the release's credentials, logging each
    request as `function`. An answer
    the provider refused as unauthorized is a failure that needs a person.
    """
    @spec call(module(), Context.t(), atom(), [term()]) :: term()
    def call(provider, %Context{} = ctx, function, args) do
      provider
      |> PaymentProviders.Provider.apply_with(function, args, options(provider, ctx, function))
      |> refused(provider)
    end

    @doc """
    Answers `provider`'s notification to `ctx`'s connection through
    `PaymentProviders.Notification.handle/3` with `orders`: verified and the
    payment fetched again with the connection's credentials, the fetch logged
    as `:callback` (`platform/FR-364`).
    """
    @spec callback(module(), Context.t(), Plug.Conn.t(), PaymentProviders.Notification.orders()) ::
            {Plug.Conn.status(), term()}
    def callback(provider, %Context{} = ctx, conn, orders),
      do:
        PaymentProviders.Notification.handle(
          provider,
          conn,
          orders,
          options(provider, ctx, :callback)
        )

    defp options(provider, ctx, operation) do
      provider.config(Map.merge(ctx.settings, ctx.secrets)) ++
        [on_exchange: Context.exchange(ctx, operation)] ++ req_options()
    end

    @req_keys [:req_options, :yookassa_req_options, :ameriabank_req_options, :tochka_req_options]

    defp req_options do
      case Lagrange.Config.get_env(:lagrange_kernel, Lagrange.Integrations, [])[:req_options] do
        nil -> []
        options -> Enum.map(@req_keys, &{&1, options})
      end
    end

    @doc """
    Proves the credentials by asking the provider for a payment that does not
    exist: an answer naming it unknown passes, refused credentials need a
    person, and no answer may pass later.
    """
    @spec check(module(), Context.t()) :: :ok | {:error, Failure.t()}
    def check(provider, ctx) do
      case call(provider, ctx, :payment, ["lagrange-check"]) do
        {:ok, _payment} ->
          :ok

        {:error, %Failure{} = failure} ->
          {:error, failure}

        {:error, {_provider, status, _body}} when status in 400..499 ->
          :ok

        {:error, reason} ->
          {:error,
           %Failure{reason: "#{provider.name()} did not answer the check: #{kind(reason)}"}}
      end
    end

    defp refused({:error, reason} = answer, provider) do
      if kind(reason) == :unauthorized,
        do:
          {:error,
           %Failure{
             reason: "#{provider.name()} refused the credentials",
             permanent?: true,
             needs_person?: true
           }},
        else: answer
    end

    defp refused(answer, _provider), do: answer

    defp kind({provider, status, _body} = reason) when is_atom(provider) and is_integer(status),
      do: PaymentProviders.Http.kind(reason)

    defp kind(%{__exception__: true}), do: :unreachable
    defp kind(reason), do: inspect(reason)
  end

  defmodule Lagrange.Integrations.Providers.Payments.Stripe do
    @moduledoc "Stripe as a `:payments` connection (`platform/FR-362`)."
    @moduledoc tier: :public
    use Lagrange.Integrations.Providers.Payments, provider: PaymentProviders.Providers.Stripe
  end

  defmodule Lagrange.Integrations.Providers.Payments.YooKassa do
    @moduledoc "YooKassa as a `:payments` connection (`platform/FR-362`)."
    @moduledoc tier: :public
    use Lagrange.Integrations.Providers.Payments, provider: PaymentProviders.Providers.YooKassa
  end

  defmodule Lagrange.Integrations.Providers.Payments.Tochka do
    @moduledoc "Tochka Bank as a `:payments` connection (`platform/FR-362`)."
    @moduledoc tier: :public
    use Lagrange.Integrations.Providers.Payments, provider: PaymentProviders.Providers.Tochka
  end

  defmodule Lagrange.Integrations.Providers.Payments.AmeriaBank do
    @moduledoc "AmeriaBank as a `:payments` connection (`platform/FR-362`)."
    @moduledoc tier: :public
    use Lagrange.Integrations.Providers.Payments, provider: PaymentProviders.Providers.AmeriaBank
  end
end
