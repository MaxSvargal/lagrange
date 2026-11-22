if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config) do
  defmodule Lagrange.Hosting.Test.Mechanism do
    @moduledoc """
    An `ExSandbox.Mechanism` double a test installs for itself
    (`testing/FR-311`): it registers under a stack for the calling test and
    the processes it starts, records every callback in call order with the
    sandbox it was handed, and answers the way the test asked.

    Modes:

      * `:healthy` -- every callback succeeds; `provision/1`, `start/1`,
        `stop/1` and `destroy/1` move the reported status as compute would.
      * `:failing` -- every callback answers `{:error, :mechanism_error}`
        until `heal/0`.
      * `:healing` -- the first call of each callback on a sandbox answers
        `{:error, :mechanism_error}`, the next one succeeds.

    A sandbox nobody spoke for reports `{:ok, :absent}`.
    """
    @moduledoc tier: :extension

    @behaviour ExSandbox.Mechanism

    alias LagrangeTestKit.Config

    @modes [:healthy, :failing, :healing]

    defp initial(mode),
      do: %{
        mode: mode,
        status: %{},
        calls: [],
        next: %{},
        failed_once: MapSet.new(),
        respond: nil
      }

    @doc """
    Registers the double under `stack:` (default `:elixir`) for the calling
    test, in `mode` (`:healthy` by default). Answers the stack. The double
    keeps recording through the test's `on_exit` callbacks registered after
    this call.
    """
    @spec install(atom(), keyword()) :: atom()
    def install(mode \\ :healthy, opts \\ []) when mode in @modes do
      stack = Keyword.get(opts, :stack, :elixir)
      {:ok, agent} = Agent.start(fn -> initial(mode) end)
      ExUnit.Callbacks.on_exit(fn -> if Process.alive?(agent), do: Agent.stop(agent) end)
      Config.with_config(:lagrange_hosting, sandbox_mechanisms: %{stack => __MODULE__})
      Config.with_config(:lagrange_hosting, [{__MODULE__, agent: agent}])
      stack
    end

    @doc "Whether the calling test installed the double."
    @spec installed?() :: boolean()
    def installed?, do: agent() != nil

    @doc """
    A sandbox for the double to be handed (`testing/FR-1030/S2`): a unique
    `id`, `owner_ref` `"owner"`, `template_ref` `"elixir"` and an empty
    context, each replaced by the field `fields` names.
    """
    @spec sandbox(keyword()) :: ExSandbox.Sandbox.t()
    def sandbox(fields \\ []) do
      struct!(
        %ExSandbox.Sandbox{
          id: "sandbox-#{System.unique_integer([:positive])}",
          owner_ref: "owner",
          template_ref: "elixir",
          context: %{}
        },
        fields
      )
    end

    @doc "A call into the sandbox, answered by applying the function in the test's own node."
    @spec call(ExSandbox.Sandbox.t(), module(), atom(), [term()], timeout()) ::
            {:ok, term()} | {:error, term()}
    def call(sandbox, module, function, args, _timeout \\ 10_000),
      do: answer(sandbox, :call, nil, {:ok, apply(module, function, args)})

    @doc "Every callback asked for, as `{callback, sandbox}` in call order (`nil` for `list_running/0`)."
    @spec calls() :: [{atom(), ExSandbox.Sandbox.t() | nil}]
    def calls, do: Agent.get(agent!(), &Enum.reverse(&1.calls))

    @doc "The callbacks asked for on one sandbox (a sandbox or its id), in call order."
    @spec calls(term()) :: [atom()]
    def calls(sandbox) do
      wanted = id(sandbox)
      for {callback, %{id: ^wanted}} <- calls(), do: callback
    end

    @doc "The sandbox the latest call of `callback` was handed, or `nil`."
    @spec last(atom()) :: ExSandbox.Sandbox.t() | nil
    def last(callback) do
      Agent.get(agent!(), fn state ->
        Enum.find_value(state.calls, fn
          {^callback, sandbox} -> sandbox
          _ -> nil
        end)
      end)
    end

    @doc "Makes the next call of `callback`, on any sandbox, answer `{:error, reason}`."
    @spec fail_next(atom(), term()) :: :ok
    def fail_next(callback, reason \\ :mechanism_error),
      do: Agent.update(agent!(), &put_in(&1.next[callback], reason))

    @doc "Turns the double `:healthy` and drops any pending `fail_next/2`."
    @spec heal() :: :ok
    def heal, do: Agent.update(agent!(), &%{&1 | mode: :healthy, next: %{}})

    @doc "What `status/1` reports for a sandbox (a sandbox or its id), without recording a call."
    @spec status_of(term()) :: {:ok, atom()} | {:error, term()}
    def status_of(sandbox),
      do: Agent.get(agent!(), &Map.get(&1.status, id(sandbox), {:ok, :absent}))

    @doc "Sets what `status/1` reports for a sandbox: a bare status or a whole answer."
    @spec set_status(term(), atom() | {:ok, atom()} | {:error, term()}) :: :ok
    def set_status(sandbox, answer),
      do: Agent.update(agent!(), &put_in(&1.status[id(sandbox)], normalize(answer)))

    @impl true
    def provision(sandbox),
      do:
        answer(
          sandbox,
          :provision,
          :provisioned,
          {:ok, %{sandbox | mechanism_ref: "fake-" <> sandbox.id}}
        )

    @impl true
    def start(sandbox) do
      context = Map.put(sandbox.context || %{}, :address, address_for(sandbox))
      answer(sandbox, :start, :running, {:ok, %{sandbox | context: context}})
    end

    @impl true
    def stop(sandbox), do: answer(sandbox, :stop, :stopped, {:ok, sandbox})

    @impl true
    def destroy(sandbox), do: answer(sandbox, :destroy, :absent, :ok)

    @impl true
    def status(sandbox) do
      case answer(sandbox, :status, nil, :ok) do
        :ok -> status_of(sandbox)
        error -> error
      end
    end

    @impl true
    def list_running do
      case answer(nil, :list_running, nil, :ok) do
        :ok ->
          {:ok,
           Agent.get(agent!(), fn state ->
             for {id, {:ok, :running}} <- state.status, do: "fake-" <> id
           end)}

        error ->
          error
      end
    end

    @impl true
    def usage(sandbox), do: answer(sandbox, :usage, nil, {:ok, %{}})

    @doc """
    Makes a successful `execute/3` answer with what `respond` returns for
    the command, `{cmd, args}`: the completion's fields to set, or `nil`
    for the empty success.
    """
    @spec on_execute(({String.t(), [String.t()]} -> map() | nil)) :: :ok
    def on_execute(respond) when is_function(respond, 1),
      do: Agent.update(agent!(), &%{&1 | respond: respond})

    @impl true
    def execute(sandbox, {_cmd, _args} = command, _opts \\ []) do
      empty = %{exit_status: 0, stdout: "", stderr: "", truncated?: false}

      with {:ok, completion} <- answer(sandbox, :execute, nil, {:ok, empty}) do
        respond = Agent.get(agent!(), & &1.respond)
        {:ok, Map.merge(completion, (respond && respond.(command)) || %{})}
      end
    end

    @impl true
    def required_capabilities, do: []

    @impl true
    def constructed_capabilities, do: []

    @impl true
    def address(sandbox) do
      case status_of(sandbox) do
        {:ok, :running} -> {:ok, address_for(sandbox)}
        _ -> {:ok, nil}
      end
    end

    defp answer(sandbox, callback, moves_to, success) do
      id = if sandbox, do: id(sandbox)

      Agent.get_and_update(agent!(), fn state ->
        state = %{state | calls: [{callback, sandbox} | state.calls]}

        case failure(state, callback, id) do
          {reason, state} ->
            {{:error, reason}, state}

          nil ->
            state = if moves_to && id, do: put_in(state.status[id], {:ok, moves_to}), else: state
            {success, state}
        end
      end)
    end

    defp failure(%{next: next} = state, callback, _id) when is_map_key(next, callback),
      do: {Map.fetch!(next, callback), %{state | next: Map.delete(next, callback)}}

    defp failure(%{mode: :failing} = state, _callback, _id), do: {:mechanism_error, state}

    defp failure(%{mode: :healing, failed_once: failed} = state, callback, id) do
      if MapSet.member?(failed, {callback, id}),
        do: nil,
        else: {:mechanism_error, %{state | failed_once: MapSet.put(failed, {callback, id})}}
    end

    defp failure(_state, _callback, _id), do: nil

    defp agent, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:agent]

    defp agent! do
      agent() ||
        raise ArgumentError,
              "#{inspect(__MODULE__)} is not installed for this test: call install/2 first"
    end

    defp address_for(sandbox),
      do: "127.0.0.1:" <> to_string(:erlang.phash2(id(sandbox), 10_000) + 40_000)

    defp normalize({tag, _} = answer) when tag in [:ok, :error], do: answer
    defp normalize(atom) when is_atom(atom), do: {:ok, atom}

    defp id(%{id: id}), do: id
    defp id(id) when is_binary(id), do: id

    @doc false
    def given_sandbox(_context, mode), do: install(mode || :healthy)
  end
end
