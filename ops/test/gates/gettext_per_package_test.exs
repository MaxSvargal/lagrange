# protects: testing/FR-1426 - the gettext step reports each package to the
# build registry, so a lane waits only for the catalogues its directory reads.
defmodule Ops.Gates.GettextPerPackageTest do
  # The build registry is one per VM, so no other test may see it open.
  use ExUnit.Case, async: false

  alias Gatehouse.Gates
  alias Gatehouse.Tests.BuildRegistry
  alias Ops.Gates.Runs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @deadline 30_000

  setup %{tmp_dir: root} do
    previous = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous) end)
    File.write!(Path.join(root, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(root, "mix.lock"), "%{}\n")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    for name <- ~w(a b), do: package(root, name)
    :ok
  end

  defp package(root, name) do
    dir = Path.join(root, "packages/#{name}")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.mkdir_p!(Path.join(dir, "priv/gettext"))
    File.write!(Path.join(dir, "priv/gettext/default.pot"), "msgid \"\"\nmsgstr \"\"\n")
    File.write!(Path.join(dir, "lib/#{name}.ex"), "defmodule #{Macro.camelize(name)} do\nend\n")

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project
      def project, do: [app: :#{name}, version: "0.0.0", deps: []]
    end
    """)
  end

  # The check of `b` waits for a release and then answers `b`.
  defp held_check(test, b) do
    fn _root, project ->
      send(test, {:checked, project})

      if project == "packages/b" do
        send(test, {:held, self()})
        receive(do: (:release -> b))
      else
        []
      end
    end
  end

  # The push gate's `gettext` and suites steps under the registry the prepush
  # opens, the suites step with the needs the prepush gives it among them. Its
  # lanes, one per package, start when the registry lets them.
  defp push_gate(root, check) do
    test = self()

    needs =
      Ops.Gates.list(:prepush)
      |> Enum.find(& &1.suites)
      |> Map.fetch!(:needs)
      |> Enum.filter(&(&1 == "gettext"))

    lanes = fn _argv ->
      for name <- ~w(a b) do
        Task.async(fn ->
          ready = BuildRegistry.await(Path.join(root, "packages/#{name}"))
          if ready == :ok, do: send(test, {:lane, name})
          ready
        end)
      end
      |> Task.await_many(:infinity)
      |> Enum.find_value(:ok, fn
        :ok -> nil
        {:failed, builds} -> {:error, "a lane did not start: #{inspect(builds)}"}
      end)
    end

    steps = [
      %Gatehouse.Step{
        name: "gettext",
        fix: nil,
        after: [],
        run: fn _argv -> Runs.catalogues(root, check: check) end
      },
      %Gatehouse.Step{name: "affected", fix: nil, after: [], needs: needs, run: lanes}
    ]

    Task.async(fn ->
      BuildRegistry.with_open(root, Runs.build_writers(root), fn -> Gates.run(steps) end)
    end)
  end

  @tag scenario: "testing/FR-1426/S1"
  test "S1 a lane starts once its own package's catalogues are checked", %{tmp_dir: root} do
    [suites] = Enum.filter(Ops.Gates.list(:prepush), & &1.suites)
    refute "gettext" in suites.needs

    gate = push_gate(root, held_check(self(), []))
    assert_receive {:held, check}, @deadline
    assert_receive {:lane, "a"}, @deadline
    refute_receive {:lane, "b"}, 100

    send(check, :release)
    assert_receive {:lane, "b"}, @deadline
    assert Enum.all?(Task.await(gate, @deadline), &(&1.status == :ok))
  end

  @tag scenario: "testing/FR-1426/S2"
  test "S2 a stale catalogue holds its own package's lanes", %{tmp_dir: root} do
    gate = push_gate(root, held_check(self(), ["packages/b: a fresh extract differs"]))
    assert_receive {:held, check}, @deadline
    assert_receive {:lane, "a"}, @deadline
    send(check, :release)

    results = Map.new(Task.await(gate, @deadline), &{&1.step.name, &1})
    refute_received {:lane, "b"}
    assert results["gettext"].status == :failed
    assert results["gettext"].message =~ "packages/b: a fresh extract differs"
    refute results["gettext"].message =~ "packages/a"
  end

  @tag scenario: "testing/FR-1426/S3"
  test "S3 a package skipped on its hash does not wait", %{tmp_dir: root} do
    Runs.catalogues(root, check: fn _root, _project -> [] end)
    File.write!(Path.join(root, "packages/b/lib/b.ex"), "defmodule B do\n  def x, do: 1\nend\n")

    gate = push_gate(root, held_check(self(), []))
    assert_receive {:held, check}, @deadline
    assert_receive {:lane, "a"}, @deadline
    refute_received {:lane, "b"}
    refute_received {:checked, "packages/a"}

    send(check, :release)
    assert Enum.all?(Task.await(gate, @deadline), &(&1.status == :ok))
  end
end
