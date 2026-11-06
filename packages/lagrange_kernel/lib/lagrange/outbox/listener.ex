defmodule Lagrange.Outbox.Listener do
  @moduledoc """
  The body of a durable signal listener (`platform/FR-121`). A listener
  that `AshOban.Signals` delivers is a generic action whose implementation
  uses this module and defines `listen/3`:

  ```elixir
  signals_in do
    from MyApp.Sales.Signals do
      on :document_posted, :recalculate, delivery: {AshOban.Signals, queue: :effects}
    end
  end

  action :recalculate do
    argument :signal, MyApp.Sales.Signals.DocumentPosted, allow_nil?: false
    run MyApp.Ledgers.Recalculate
  end

  defmodule MyApp.Ledgers.Recalculate do
    use Lagrange.Outbox.Listener

    @impl Lagrange.Outbox.Listener
    def listen(input, _opts, context), do: ...
  end
  ```

  `run/3` opens one transaction on the platform repo. It answers `:ok` when
  a `Lagrange.Outbox.SignalReceipt` names the signal's id and the listener
  (its resource and action); otherwise it runs `listen/3` and records the
  receipt. An error or a raise in `listen/3` rolls back the receipt with
  the body's writes, so the job's retry runs the body again under the same
  tenant and actor. The body takes effect once per signal as long as it
  writes only to the platform repo; a call outside it is a declared effect
  (`platform/FR-023`).

  A job that runs under a tenant acts for its stored person only while that
  person is a member of the tenant (`engine/FR-570`); otherwise the job is
  cancelled with `:actor_unavailable` and `listen/3` does not run.
  """
  @moduledoc tier: :extension

  require Logger

  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.User
  alias Lagrange.Outbox.SignalReceipt

  @doc "Runs the listener's body for `input.arguments.signal`."
  @callback listen(
              Ash.ActionInput.t(),
              keyword(),
              Ash.Resource.Actions.Implementation.Context.t()
            ) :: :ok | {:ok, term()} | {:error, term()}

  defmacro __using__(_opts) do
    quote do
      use Ash.Resource.Actions.Implementation
      @behaviour Lagrange.Outbox.Listener

      @impl Ash.Resource.Actions.Implementation
      def run(input, opts, context),
        do: Lagrange.Outbox.Listener.run(__MODULE__, input, opts, context)
    end
  end

  @doc false
  @spec run(
          module(),
          Ash.ActionInput.t(),
          keyword(),
          Ash.Resource.Actions.Implementation.Context.t()
        ) :: :ok | {:ok, term()} | {:error, term()}
  def run(module, input, opts, context) do
    if acting_for_member?(context) do
      receive_once(module, input, opts, context)
    else
      actor_unavailable(input, context)
    end
  end

  defp acting_for_member?(%{tenant: tenant, actor: %User{} = user}) when is_binary(tenant),
    do: Binding.member?(user, tenant)

  defp acting_for_member?(_context), do: true

  defp actor_unavailable(input, context) do
    job = input.context[:ash_oban][:job]

    Logger.warning(
      "durable listener #{inspect(input.resource)}.#{input.action.name} cancelled job " <>
        "#{job && job.id} in tenant #{context.tenant}: actor_unavailable"
    )

    {:error, AshOban.Errors.CancelJob.exception(reason: :actor_unavailable)}
  end

  defp receive_once(module, input, opts, context) do
    %{signal_id: signal_id} = input.arguments.signal
    listener = "#{inspect(input.resource)}.#{input.action.name}"
    repo = AshPostgres.DataLayer.Info.repo(SignalReceipt, :mutate)

    repo.transaction(fn ->
      if received?(signal_id, listener) do
        :ok
      else
        input
        |> module.listen(opts, context)
        |> receipt(signal_id, listener, context, repo)
      end
    end)
    |> case do
      {:ok, answer} -> answer
      {:error, error} -> {:error, error}
    end
  end

  defp receipt({:error, error}, _signal_id, _listener, _context, repo), do: repo.rollback(error)

  defp receipt(answer, signal_id, listener, context, repo) do
    SignalReceipt
    |> Ash.Changeset.for_create(
      :record,
      %{signal_id: signal_id, listener: listener, tenant_id: tenant_id(context.tenant)},
      authorize?: false
    )
    |> Ash.create()
    |> case do
      {:ok, _receipt} -> answer
      {:error, error} -> repo.rollback(error)
    end
  end

  defp received?(signal_id, listener) do
    require Ash.Query

    SignalReceipt
    |> Ash.Query.filter(signal_id == ^signal_id and listener == ^listener)
    |> Ash.exists?(authorize?: false)
  end

  defp tenant_id(tenant) when is_binary(tenant), do: tenant
  defp tenant_id(_tenant), do: nil
end
