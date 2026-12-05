defmodule LagrangeTestKit.Ports do
  @moduledoc """
  Port fakes for one test (`testing/FR-056`), on Mox: a fake is checked
  against the port's behaviour when it is bound, and an expected call count
  is verified when the test ends. A product names its ports' behaviours
  with `config :lagrange_test_kit, ports: [mailer: MyApp.Mailer]` and reads a
  port through its port reader, which returns the binding the calling test
  or a test along its callers made.
  """

  @server {:global, Mox.Server}
  @ports {__MODULE__, :ports}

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
  Binds a Mox mock for `port` whose callback runs `fun`, and expects `count`
  calls to it by the time the test ends. `fun` is the callback's body; pass
  `{name, fun}` when the behaviour has two callbacks of `fun`'s arity.
  """
  @spec expect_port(atom(), function() | {atom(), function()}, non_neg_integer()) :: :ok
  def expect_port(port, fun, count) when is_atom(port) and is_integer(count) and count >= 0 do
    behaviour = behaviour!(port)
    {name, fun} = callback!(behaviour, fun)
    mock = mock!(port, behaviour)
    owner = self()

    Mox.verify_on_exit!()
    Mox.expect(mock, name, count, fun)
    Process.put(@ports, Map.put(Process.get(@ports, %{}), mock, port))
    Process.put({__MODULE__, port}, {mock, owner})
    ExUnit.Callbacks.on_exit({__MODULE__, mock}, fn -> check!(owner, %{mock => port}) end)
    :ok
  end

  @doc false
  @spec impl(atom()) :: module() | nil
  def impl(port) do
    case LagrangeTestKit.Owner.value({__MODULE__, port}) do
      {:ok, {mock, owner}} -> allow(mock, owner)
      {:ok, impl} -> impl
      :error -> nil
    end
  end

  @doc false
  @spec verify!(pid()) :: :ok
  def verify!(owner), do: check!(owner, ports(owner))

  defp check!(owner, ports) do
    failed =
      for {mock, expectations} <- NimbleOwnership.get_owned(@server, owner, %{}),
          port = ports[mock],
          port != nil,
          {{^mock, name, arity}, {total, [_ | _] = pending, _stub}} <- expectations,
          do: {mock, port, name, arity, total, total - length(pending)}

    for mock <- failed |> Enum.map(&elem(&1, 0)) |> Enum.uniq(), do: settle(owner, mock)

    if failed != [] do
      raise ExUnit.AssertionError,
        message:
          Enum.map_join(failed, "\n", fn {_mock, port, name, arity, total, calls} ->
            "port #{inspect(port)} expected #{total} call(s) to #{name}/#{arity}, got #{calls}"
          end)
    end

    :ok
  end

  defp settle(owner, mock) do
    NimbleOwnership.get_and_update(@server, owner, mock, fn expectations ->
      {:ok,
       Map.new(expectations, fn {key, {total, _pending, stub}} -> {key, {total, [], stub}} end)}
    end)
  end

  defp ports(owner) when owner == self(), do: Process.get(@ports, %{})

  defp ports(owner) do
    with {:dictionary, dictionary} <- Process.info(owner, :dictionary),
         {_key, found} <- List.keyfind(dictionary, @ports, 0) do
      found
    else
      _absent -> %{}
    end
  end

  defp allow(mock, owner) when owner == self(), do: mock

  defp allow(mock, owner) do
    if Process.alive?(owner), do: Mox.allow(mock, owner, self())
    mock
  rescue
    ArgumentError -> mock
  end

  defp behaviour!(port) do
    ports = LagrangeTestKit.Config.get_env(:lagrange_test_kit, :ports, [])

    case ports[port] do
      nil ->
        raise ArgumentError,
              "no behaviour for port #{inspect(port)}; name it in " <>
                "`config :lagrange_test_kit, ports: [#{port}: MyApp.Behaviour]`"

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

  @doc false
  # The mock of each declared port, made once before the first test, so none is made in a test.
  @spec mock_all!() :: :ok
  def mock_all! do
    for {port, behaviour} <- LagrangeTestKit.Config.get_env(:lagrange_test_kit, :ports, []) do
      Code.ensure_loaded!(behaviour)
      mock!(port, behaviour)
    end

    :ok
  end

  defp mock!(port, behaviour) do
    {:ok, _started} = Application.ensure_all_started(:mox)
    mock = Module.concat([__MODULE__.Mock, Macro.camelize(Atom.to_string(port)), behaviour])

    :global.trans({__MODULE__, mock}, fn ->
      if not Code.ensure_loaded?(mock), do: Mox.defmock(mock, for: behaviour)
    end)

    mock
  end
end
