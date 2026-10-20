defmodule Axonn.TestKit.Ports do
  @moduledoc """
  Port fakes for one test (`testing/FR-056`), on Mox's contract: a fake is
  checked against the port's behaviour when it is bound, and an expected
  call count is verified when the test ends. A product names its ports'
  behaviours with `config :axonn_test_kit, ports: [mailer: MyApp.Mailer]`
  and reads a port through its port reader, which returns the binding the
  calling test or a test along its callers made.
  """

  @expectations {__MODULE__, :expectations}

  @doc """
  Binds `impl` as `port` for the calling test and the processes it starts.
  Raises naming each callback of the port's behaviour `impl` lacks.
  """
  @spec stub_port(atom(), module()) :: :ok
  def stub_port(port, impl) when is_atom(port) and is_atom(impl) do
    behaviour = behaviour!(port)

    case missing(behaviour, impl) do
      [] ->
        Process.put({__MODULE__, port}, impl)
        :ok

      missing ->
        raise ArgumentError,
              "#{inspect(impl)} cannot stand in for port #{inspect(port)}: it lacks " <>
                Enum.map_join(missing, ", ", fn {name, arity} -> "#{name}/#{arity}" end) <>
                " of #{inspect(behaviour)}"
    end
  end

  @doc """
  Binds a fake for `port` whose callback runs `fun`, and expects `count`
  calls to it by the time the test ends. `fun` is the callback's body; pass
  `{name, fun}` when the behaviour has two callbacks of `fun`'s arity.
  """
  @spec expect_port(atom(), function() | {atom(), function()}, non_neg_integer()) :: :ok
  def expect_port(port, fun, count) when is_atom(port) and is_integer(count) and count >= 0 do
    behaviour = behaviour!(port)
    {name, fun} = callback!(behaviour, fun)

    expectation = %{
      port: port,
      behaviour: behaviour,
      name: name,
      arity: arity(fun),
      fun: fun,
      expected: count,
      counter: :counters.new(2, [:atomics])
    }

    Process.put(@expectations, Process.get(@expectations, []) ++ [expectation])
    Process.put({__MODULE__, port}, fake!(behaviour))
    ExUnit.Callbacks.on_exit(fn -> check!([expectation]) end)
    :ok
  end

  @doc false
  @spec impl(atom()) :: module() | nil
  def impl(port) do
    case Axonn.TestKit.Owner.value({__MODULE__, port}) do
      {:ok, impl} -> impl
      :error -> nil
    end
  end

  @doc false
  @spec verify!(pid()) :: :ok
  def verify!(owner) do
    owner |> expectations() |> check!()
  end

  @doc false
  def dispatch(behaviour, name, args) do
    arity = length(args)

    candidates =
      case Axonn.TestKit.Owner.value(@expectations) do
        {:ok, all} ->
          Enum.filter(all, &(&1.behaviour == behaviour and &1.name == name and &1.arity == arity))

        :error ->
          []
      end

    case Enum.find(candidates, &(:counters.get(&1.counter, 1) < &1.expected)) ||
           List.last(candidates) do
      nil ->
        raise ArgumentError, "no expectation for #{inspect(behaviour)}.#{name}/#{arity}"

      expectation ->
        :counters.add(expectation.counter, 1, 1)
        apply(expectation.fun, args)
    end
  end

  defp check!(expectations) do
    failed =
      expectations
      |> Enum.filter(&(:counters.get(&1.counter, 2) == 0))
      |> Enum.map(fn expectation ->
        :counters.put(expectation.counter, 2, 1)
        {expectation, :counters.get(expectation.counter, 1)}
      end)
      |> Enum.reject(fn {expectation, calls} -> calls == expectation.expected end)

    if failed != [] do
      raise ExUnit.AssertionError,
        message:
          Enum.map_join(failed, "\n", fn {e, calls} ->
            "port #{inspect(e.port)} expected #{e.expected} call(s) to #{e.name}/#{e.arity}, got #{calls}"
          end)
    end

    :ok
  end

  defp expectations(owner) when owner == self(), do: Process.get(@expectations, [])

  defp expectations(owner) do
    with {:dictionary, dictionary} <- Process.info(owner, :dictionary),
         {_key, found} <- List.keyfind(dictionary, @expectations, 0) do
      found
    else
      _absent -> []
    end
  end

  defp behaviour!(port) do
    ports = Axonn.TestKit.Config.get_env(:axonn_test_kit, :ports, [])

    case ports[port] do
      nil ->
        raise ArgumentError,
              "no behaviour for port #{inspect(port)}; name it in " <>
                "`config :axonn_test_kit, ports: [#{port}: MyApp.Behaviour]`"

      behaviour ->
        Code.ensure_loaded!(behaviour)
        behaviour
    end
  end

  defp callbacks(behaviour) do
    optional = behaviour.behaviour_info(:optional_callbacks)
    behaviour.behaviour_info(:callbacks) -- optional
  end

  defp missing(behaviour, impl) do
    Code.ensure_loaded(impl)

    for {name, arity} <- callbacks(behaviour),
        not function_exported?(impl, name, arity),
        do: {name, arity}
  end

  defp callback!(behaviour, {name, fun}) when is_atom(name) and is_function(fun) do
    if {name, arity(fun)} in behaviour.behaviour_info(:callbacks),
      do: {name, fun},
      else: raise(ArgumentError, "#{inspect(behaviour)} has no callback #{name}/#{arity(fun)}")
  end

  defp callback!(behaviour, fun) when is_function(fun) do
    case for {name, arity} <- behaviour.behaviour_info(:callbacks), arity == arity(fun), do: name do
      [name] ->
        {name, fun}

      [] ->
        raise ArgumentError, "#{inspect(behaviour)} has no callback of arity #{arity(fun)}"

      names ->
        raise ArgumentError,
              "#{inspect(behaviour)} has #{Enum.map_join(names, ", ", &"#{&1}/#{arity(fun)}")}; " <>
                "pass {name, fun}"
    end
  end

  defp arity(fun), do: :erlang.fun_info(fun)[:arity]

  defp fake!(behaviour) do
    fake = Module.concat(__MODULE__.Fake, behaviour)

    :global.trans({__MODULE__, fake}, fn ->
      if not Code.ensure_loaded?(fake) do
        functions =
          for {name, arity} <- behaviour.behaviour_info(:callbacks) do
            args = Macro.generate_arguments(arity, __MODULE__)

            quote do
              def unquote(name)(unquote_splicing(args)) do
                Axonn.TestKit.Ports.dispatch(unquote(behaviour), unquote(name), unquote(args))
              end
            end
          end

        Module.create(fake, functions, Macro.Env.location(__ENV__))
      end
    end)

    fake
  end
end
