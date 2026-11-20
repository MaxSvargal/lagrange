defmodule LagrangeTestKit.ConvergedTest.Fixture do
  use ExUnit.Case, register: false

  alias LagrangeTestKit.Converged

  setup_all context do
    Converged.open(context.spec, runner: context.runner, turn: context.turn)
  end

  for n <- 1..4 do
    test "check #{n}", %{converged: host} do
      Converged.check(host, "check #{unquote(n)}", ["#{unquote(n)}"])
    end
  end
end

defmodule LagrangeTestKit.ConvergedTest do
  use ExUnit.Case, async: true

  alias LagrangeTestKit.ConvergedTest.Fixture

  defp spec do
    %{
      up: fn -> ["fake", "up"] end,
      converge: &["fake", "converge", &1],
      exec: &["fake", "exec", &1 | &2],
      down: &["fake", "down", &1]
    }
  end

  defp runner(test, opts) do
    fn command ->
      send(test, {:ran, command})

      case command do
        ["fake", "up"] -> {"c1\n", 0}
        ["fake", "converge", "c1"] -> Keyword.get(opts, :converge, {"ok", 0})
        ["fake", "exec", "c1", n] -> Keyword.get(opts, :exec, fn _ -> {"ok", 0} end).(n)
        ["fake", "down", "c1"] -> {"", 0}
      end
    end
  end

  defp turn(test, waited_ms) do
    fn ->
      send(test, :turn)
      {fn -> send(test, :release) end, waited_ms}
    end
  end

  defp run_module(opts) do
    test = self()

    context = %{
      module: Fixture,
      case: Fixture,
      spec: spec(),
      runner: runner(test, opts),
      turn: turn(test, Keyword.get(opts, :waited_ms, 0))
    }

    {results, :ok} =
      isolated(fn ->
        case outcome(fn -> Fixture.__ex_unit__(:setup_all, context) end) do
          {:ok, shared} ->
            send(test, {:context, shared})

            for %{name: name} <- Fixture.__ex_unit__().tests do
              {outcome, :ok} =
                isolated(fn ->
                  outcome(fn -> apply(Fixture, name, [Map.put(shared, :test, name)]) end)
                end)

              {name, outcome}
            end

          failed ->
            [setup_all: failed]
        end
      end)

    {results, events()}
  end

  defp isolated(fun) do
    caller = self()

    {pid, ref} =
      spawn_monitor(fn ->
        ExUnit.OnExitHandler.register(self())
        result = fun.()
        send(caller, {:isolated, self(), result, ExUnit.OnExitHandler.run(self(), :infinity)})
      end)

    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
    assert_received {:isolated, ^pid, result, exits}
    {result, exits}
  end

  defp outcome(fun) do
    {:ok, fun.()}
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp events do
    receive do
      {:ran, [_, step | _]} -> [step | events()]
      event when event in [:turn, :release] -> [event | events()]
    after
      0 -> []
    end
  end

  defp failed(results), do: for({name, {:error, message}} <- results, do: {name, message})

  @tag scenario: "testing/FR-1101/S1"
  test "four checks run against one container, brought up, converged and down once" do
    {results, events} = run_module([])

    assert failed(results) == []
    assert length(results) == 4
    assert events == [:turn, "up", "converge", "exec", "exec", "exec", "exec", "down", :release]
  end

  @tag scenario: "testing/FR-1101/S2"
  test "a failed check is reported under its name and the others pass" do
    exec = fn
      "2" -> {"no such unit", 1}
      _ -> {"ok", 0}
    end

    {results, _events} = run_module(exec: exec)

    assert [{:"test check 2", message}] = failed(results)
    assert message =~ ~s("check 2") and message =~ "no such unit"
    assert Enum.count(results, &match?({_, {:ok, _}}, &1)) == 3
  end

  @tag scenario: "testing/FR-1101/S3"
  test "a first check that raises still brings the container down once" do
    exec = fn
      "1" -> raise "the runner lost the container"
      _ -> {"ok", 0}
    end

    {results, events} = run_module(exec: exec)

    assert [{:"test check 1", "the runner lost the container"}] = failed(results)
    assert Enum.count(events, &(&1 == "down")) == 1
  end

  @tag scenario: "testing/FR-1101/S4"
  test "a converge that fails fails the module once, runs no check and still comes down" do
    {results, events} = run_module(converge: {"task [nginx] failed", 2})

    assert [setup_all: {:error, message}] = results
    assert message =~ "converge exited 2" and message =~ "task [nginx] failed"
    refute "exec" in events
    assert Enum.count(events, &(&1 == "down")) == 1
    assert List.last(events) == :release
  end

  @tag scenario: "testing/FR-1101/S5"
  test "the turn is taken once, released after down, and its wait is in the context" do
    {_results, events} = run_module(waited_ms: 250)

    assert Enum.count(events, &(&1 == :turn)) == 1
    assert Enum.count(events, &(&1 == :release)) == 1
    assert Enum.drop_while(events, &(&1 != "down")) == ["down", :release]
    assert_received {:context, %{waited_ms: waited_ms}}
    assert waited_ms >= 250
  end
end
