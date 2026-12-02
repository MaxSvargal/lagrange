defmodule LagrangeTestKit.FixturesWorldTest.Emails do
  @moduledoc false
  alias KitTest.{Repo, Subscriber}

  def insert!(email), do: Repo.insert!(%Subscriber{email: email})

  def world do
    Subscriber
    |> Repo.all()
    |> Enum.map(& &1.email)
    |> Enum.filter(&String.ends_with?(&1, "@world.example"))
    |> Enum.sort()
  end
end

defmodule LagrangeTestKit.FixturesWorldTest.Rows do
  use KitTest.DataCase, async: true, register: false

  alias LagrangeTestKit.FixturesWorldTest.Emails

  setup_all context do
    LagrangeTestKit.Fixtures.world(:world,
      repo: KitTest.Repo,
      build: fn ->
        send(context.listener, :built)
        Emails.insert!("built@world.example")
      end
    )
  end

  test "1 writes a second row", context do
    Emails.insert!("written@world.example")
    send(context.listener, {:saw, 1, context.world.email, Emails.world()})
  end

  test "2 reads the world", context do
    started = Task.async(&Emails.world/0) |> Task.await()
    send(context.listener, {:saw, 2, context.world.email, Emails.world(), started})
  end
end

defmodule LagrangeTestKit.FixturesWorldTest.Aborted do
  use KitTest.DataCase, async: true, register: false

  alias LagrangeTestKit.FixturesWorldTest.Emails

  setup_all do
    LagrangeTestKit.Fixtures.world(:world,
      repo: KitTest.Repo,
      build: fn -> Emails.insert!("built@world.example") end
    )
  end

  test "1 aborts the transaction", context do
    failed =
      Ecto.Adapters.SQL.query(KitTest.Repo, "SELECT 1/0", [], sandbox_subtransaction: false)

    send(context.listener, {:failed, failed})
  end

  test "2 reads the world", context do
    send(context.listener, {:saw, 2, Emails.world()})
  end
end

defmodule LagrangeTestKit.FixturesWorldTest.Committing do
  use KitTest.DataCase, async: false, register: false

  alias LagrangeTestKit.FixturesWorldTest.Emails

  @moduletag :committing

  setup_all context do
    LagrangeTestKit.Fixtures.world(:world,
      repo: KitTest.Repo,
      build: fn ->
        send(context.listener, :built)
        Emails.insert!("built@world.example")
      end
    )
  end

  test "1 runs", context do
    send(context.listener, {:ran, 1})
  end
end

defmodule LagrangeTestKit.FixturesWorldTest do
  @moduledoc "`testing/FR-1534`: a module builds its database world once and each test rolls back to it."
  use ExUnit.Case, async: true

  alias LagrangeTestKit.FixturesWorldTest.{Aborted, Committing, Rows}

  defp run_module(module) do
    %ExUnit.TestModule{tags: tags, tests: tests} = module.__ex_unit__()
    context = Map.merge(tags, %{module: module, case: module, async: true, listener: self()})

    {results, :ok} =
      isolated(fn ->
        case outcome(fn -> module.__ex_unit__(:setup_all, context) end) do
          {:ok, shared} ->
            for %{name: name, tags: test_tags} <- Enum.sort_by(tests, & &1.name) do
              {result, :ok} =
                isolated(fn ->
                  outcome(fn ->
                    test_context =
                      test_tags |> Map.merge(shared) |> Map.put(:test, name)

                    apply(module, name, [module.__ex_unit__(:setup, test_context)])
                  end)
                end)

              {name, result}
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

    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}, 10_000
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
      event when event == :built or elem(event, 0) in [:saw, :failed, :ran] ->
        [event | events()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1534/S1"
  test "a write is gone in the next test, and the builder ran once" do
    {results, events} = run_module(Rows)

    assert Enum.all?(results, &match?({_, {:ok, _}}, &1)), inspect(results)
    assert Enum.count(events, &(&1 == :built)) == 1

    assert {:saw, 1, "built@world.example", ["built@world.example", "written@world.example"]} in events

    assert {:saw, 2, "built@world.example", ["built@world.example"], ["built@world.example"]} in events
  end

  @tag scenario: "testing/FR-1534/S2"
  test "an aborted transaction does not break the next test" do
    {results, events} = run_module(Aborted)

    assert [{:failed, {:error, _}}] = for({:failed, _} = event <- events, do: event)
    assert Enum.all?(results, &match?({_, {:ok, _}}, &1)), inspect(results)
    assert {:saw, 2, ["built@world.example"]} in events
  end

  @tag scenario: "testing/FR-1534/S3"
  test "a committing module is refused once, naming the tag, and no test runs" do
    {results, events} = run_module(Committing)

    assert [setup_all: {:error, message}] = results
    assert message =~ ":committing"
    assert events == []
  end
end
