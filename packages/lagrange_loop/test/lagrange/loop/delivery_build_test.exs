defmodule Lagrange.Loop.DeliveryBuildTest do
  # protects: coding-loop/FR-742 a checkout moved under the same mix.lock is
  # compiled once beside the running watch, and the deliveries of a tick start
  # side by side on the build there is, none compiling the project.
  # A compact case: the subject is one watch process over a git checkout, which no
  # declaration states.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Git, NextBuild, UnitManager}

  setup %{dir: dir} do
    {product, clone} = cloned!(dir, %{}, %{".gitignore" => "/_build\n/deps\n"})
    NextBuild.stamp(clone)
    bin = UnitManager.manager!(dir, [])
    test = self()

    compile = fn ["compile"], dir ->
      send(test, {:compiling, self(), Git.commit(dir, "HEAD")})

      receive do
        :compiled -> {"", 0}
      end
    end

    opts = [start: :unit, path: bin <> ":" <> System.get_env("PATH"), cmd: compile]
    %{product: product, clone: clone, bin: bin, opts: opts}
  end

  defp deliveries(bin), do: Enum.filter(UnitManager.commands(bin), &(&1 =~ " deliver "))

  @tag scenario: "coding-loop/FR-742/S1"
  test "two deliveries after a move start side by side while one compile runs",
       %{product: product, clone: clone, bin: bin, opts: opts} do
    new = lands!(product, %{"notes.txt" => "no lock change\n"})
    for change <- ["a", "b"], do: answered!(clone, change)

    assert %{} = tick(clone, opts)
    assert_receive {:compiling, pid, ^new}
    assert pid != self()
    assert Git.commit(clone, "HEAD") == new
    assert [_, _] = commands = deliveries(bin)
    # The build in the checkout is of another commit: the command goes past Mix's check.
    for command <- commands, do: assert(command =~ "--no-deps-check")

    # The build is swapped in with no restart, and the next delivery needs no such word.
    send(pid, :compiled)
    assert %{} = ticked(clone, opts)
    refute NextBuild.behind?(clone)
    refute_received {:compiling, _, _}

    answered!(clone, "d")
    assert %{} = tick(clone, opts)
    refute List.last(deliveries(bin)) =~ "--no-deps-check"
    assert length(deliveries(bin)) == 3
  end

  @tag scenario: "coding-loop/FR-742/S2"
  test "an unmoved checkout is not compiled again", %{clone: clone, bin: bin, opts: opts} do
    answered!(clone, "a")
    assert %{} = ticked(clone, opts)
    refute_received {:compiling, _, _}
    assert [_] = deliveries(bin)
  end
end
