# protects: coding-loop/FR-1917 a coder turn never waits on load_per_core: with a turn of another loop running and the load over the loop's load_per_core but under the cores (coding-loop/FR-1922), a new turn starts at once and records no load hold
defmodule Lagrange.Loop.TurnLoadTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.HostProfile
  alias Lagrange.Loop.Store.Hold

  @tag scenario: "coding-loop/FR-1917/S1"
  test "coding-loop/FR-1917/S1 a turn starts beside a running one over the load bound", %{
    dir: dir
  } do
    machine = Path.join(dir, "machine")
    path = Path.join([dir, "host", "loop_host.exs"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "[root: #{inspect(machine)}, load_per_core: 0.5]")
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})

    change = %{"c" => %{tasks: tasks(["1.1 One"])}}
    a = repo!(Path.join(dir, "a"), change, config: "[load_per_core: 0.5]")
    b = repo!(Path.join(dir, "b"), change, config: "[load_per_core: 0.5]")

    test = self()
    overloaded = fn -> %{load: 3.0, cores: 4, proof: false, steal: 0.0} end

    held = fn name ->
      %{
        write: %{"lib/#{name}.ex" => "defmodule #{String.upcase(name)} do\nend\n"},
        run: fn _request ->
          send(test, {:turn, name, self()})

          receive do
            :go -> :ok
          end
        end
      }
    end

    first =
      Task.async(fn ->
        run_loop(a, ["c"], [held.("a")], profile: profile, waits: [load_reader: overloaded])
      end)

    assert_receive {:turn, "a", turn_a}, 30_000

    second =
      Task.async(fn ->
        run_loop(b, ["c"], [held.("b")], profile: profile, waits: [load_reader: overloaded])
      end)

    assert_receive {:turn, "b", turn_b}, 30_000
    assert Enum.filter(Ash.read!(Hold), &String.starts_with?(&1.target, "load:")) == []

    send(turn_a, :go)
    send(turn_b, :go)

    assert {{:ok, :converged, _}, _} = Task.await(first, 60_000)
    assert {{:ok, :converged, _}, _} = Task.await(second, 60_000)
  end
end
