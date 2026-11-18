defmodule LagrangeTestKit.FixturesTest.Fixture do
  use ExUnit.Case, register: false

  setup_all context do
    LagrangeTestKit.Fixtures.once(:tree, build: context.build, teardown: context.teardown)
  end

  for n <- 1..4 do
    test "test #{n}", %{tree: tree} = context do
      send(context.listener, {:saw, unquote(n), tree})
      if context.fail == unquote(n), do: raise("test #{unquote(n)} failed")
    end
  end
end

defmodule LagrangeTestKit.FixturesTest do
  use ExUnit.Case, async: true

  alias LagrangeTestKit.FixturesTest.Fixture

  defp run_module(opts) do
    listener = self()

    context = %{
      module: Fixture,
      case: Fixture,
      listener: listener,
      fail: Keyword.get(opts, :fail),
      build:
        Keyword.get(opts, :build, fn ->
          send(listener, :built)
          make_ref()
        end),
      teardown: fn tree -> send(listener, {:teardown, tree}) end
    }

    {results, :ok} =
      isolated(fn ->
        case outcome(fn -> Fixture.__ex_unit__(:setup_all, context) end) do
          {:ok, shared} ->
            for %{name: name} <- Enum.sort_by(Fixture.__ex_unit__().tests, & &1.name) do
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
      event when event == :built or elem(event, 0) in [:saw, :teardown] -> [event | events()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1100/S1"
  test "four tests share one build" do
    {results, events} = run_module([])

    assert Enum.all?(results, &match?({_, {:ok, _}}, &1))
    assert Enum.count(events, &(&1 == :built)) == 1
    trees = for {:saw, _, tree} <- events, do: tree
    assert length(trees) == 4 and length(Enum.uniq(trees)) == 1
  end

  @tag scenario: "testing/FR-1100/S2"
  test "the teardown runs once, after the fourth test, though the second failed" do
    {results, events} = run_module(fail: 2)

    assert [{:"test test 2", {:error, "test 2 failed"}}] =
             Enum.filter(results, &match?({_, {:error, _}}, &1))

    assert [{:teardown, tree}] = for({:teardown, _} = event <- events, do: event)
    assert List.last(events) == {:teardown, tree}
    assert {:saw, 4, tree} in events
  end

  @tag scenario: "testing/FR-1100/S3"
  test "a builder that raises fails the module once, naming the fixture, and runs no test" do
    {results, events} = run_module(build: fn -> raise "disk full" end)

    assert [setup_all: {:error, message}] = results
    assert message =~ ":tree" and message =~ "disk full"
    assert events == []
  end
end
