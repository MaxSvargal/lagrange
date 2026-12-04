# protects: testing/FR-1306 - sobelow and the starter end at once and count
# as passed earlier when every project passed on its hash; the compile alone
# is boundary.packages' (testing/FR-1363), which then starts no process.
defmodule Ops.Gates.StaticPassedEarlierTest do
  # The pass store and `GATEHOUSE_ALL` are shared by the VM.
  use ExUnit.Case, async: false

  alias Ops.Gates.Runs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    previous = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous) end)
    File.write!(Path.join(root, ".gatehouse.exs"), ~s([sobelow: [projects: "packages/*"]]\n))
    File.write!(Path.join(root, "mix.lock"), "%{}\n")
    File.write!(Path.join(root, "README.md"), "# fixture\n")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    package(root, "r")
    package(root, "k", ~s({:r, path: "../r"}))
    package(root, "s")
    :ok
  end

  defp package(root, name, deps \\ "") do
    write(root, "packages/#{name}/mix.exs", """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project
      def project, do: [app: :#{name}, version: "0.0.0", compilers: [:boundary | Mix.compilers()], deps: [#{deps}]]
    end
    """)

    write(root, "packages/#{name}/lib/#{name}.ex", "defmodule #{Macro.camelize(name)} do\nend\n")
  end

  defp write(root, path, text) do
    File.mkdir_p!(Path.dirname(Path.join(root, path)))
    File.write!(Path.join(root, path), text)
  end

  # The steps as the prepush runs them, over fake tools that report
  # each process they would start.
  defp steps(root) do
    test = self()

    scan = fn dir, root, _argv ->
      send(test, {:started, "sobelow " <> Path.relative_to(dir, root)})
      []
    end

    compile = fn project, _root, _env ->
      send(test, {:started, "mix compile " <> project})
      {project, 0, ""}
    end

    starter = fn _root ->
      send(test, {:started, "starter"})
      :ok
    end

    [
      %{Gatehouse.Steps.step(:sobelow) | run: &Gatehouse.Sobelow.run(&1, root, scan)},
      %Gatehouse.Step{
        name: "boundary.packages",
        run: fn argv -> Runs.boundary_packages(argv, root, compile: compile) end,
        fix: nil
      },
      %Gatehouse.Step{
        name: "starter",
        run: fn _argv -> Runs.starter(root, packages: ~w(r k), check: starter) end,
        needs: ["boundary.packages"],
        fix: nil
      }
    ]
  end

  defp gate(root) do
    results = Gatehouse.Gates.run(steps(root))
    {Map.new(results, &{&1.step.name, &1}), Gatehouse.Gates.summary(results), drain()}
  end

  defp drain(acc \\ []) do
    receive do
      {:started, process} -> drain([process | acc])
    after
      0 -> Enum.sort(acc)
    end
  end

  defp row(summary, name),
    do: summary |> String.split("\n") |> Enum.find(&String.starts_with?(String.trim(&1), name))

  @tag scenario: "testing/FR-1306/S1"
  test "an unchanged package tree passes sobelow and the starter earlier", %{tmp_dir: root} do
    {first, _summary, started} = gate(root)
    assert first["sobelow"].status == :ok
    assert first["boundary.packages"].status == :ok
    assert first["starter"].status == :ok
    assert "starter" in started

    write(root, "README.md", "# fixture, edited\n")
    {results, summary, started} = gate(root)

    assert started == []

    for name <- ["sobelow", "starter"] do
      assert results[name].status == :earlier
      assert results[name].seconds < 5
      assert row(summary, name) =~ "passed earlier"
    end
  end

  @tag scenario: "testing/FR-1306/S2"
  test "a changed package runs in every step, none passed earlier", %{tmp_dir: root} do
    gate(root)

    write(root, "packages/r/lib/r.ex", "defmodule R do\n  def changed, do: 1\nend\n")
    {results, summary, started} = gate(root)

    assert started == [
             "mix compile packages/k",
             "mix compile packages/r",
             "sobelow packages/r",
             "starter"
           ]

    for name <- ["sobelow", "boundary.packages", "starter"] do
      assert results[name].status == :ok
      refute row(summary, name) =~ "earlier"
    end
  end
end
