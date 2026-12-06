# protects: testing/FR-1125 - boundary.packages and sobelow skip a project
# whose input hash already passed, and run every project it does not hold;
# testing/FR-1289 - the compile alone of a kernel package (testing/FR-1363: in
# boundary.packages) and the starter skip on their hash;
# testing/FR-1290 - gettext extracts only a package whose hash has no pass.
defmodule Ops.Gates.StaticSkipTest do
  # `mix prepush --all` is a node-wide override of `GATEHOUSE_ALL`.
  use ExUnit.Case, async: false

  alias Ops.Gates.Runs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    previous = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous) end)
    File.write!(Path.join(root, ".gatehouse.exs"), ~s([sobelow: [projects: "packages/*"]]\n))
    File.write!(Path.join(root, "mix.lock"), "%{}\n")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    :ok
  end

  defp package(root, name, deps \\ "", extra \\ "") do
    dir = Path.join(root, "packages/#{name}")
    File.mkdir_p!(Path.join(dir, "lib"))

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project
      #{extra}
      def project, do: [app: :#{name}, version: "0.0.0", compilers: [:boundary | Mix.compilers()], deps: [#{deps}]]
    end
    """)

    write(root, "packages/#{name}/lib/#{name}.ex", "defmodule #{Macro.camelize(name)} do\nend\n")
  end

  defp write(root, path, text) do
    File.mkdir_p!(Path.dirname(Path.join(root, path)))
    File.write!(Path.join(root, path), text)
  end

  # `mix prepush --all` for the calling test, through the `:env` override.
  defp prepush_all(fun), do: Gatehouse.Config.with_override(:env, %{"GATEHOUSE_ALL" => "1"}, fun)

  defp boundary(root) do
    test = self()

    compile = fn project, _root, _env ->
      send(test, {:compiled, project})
      {project, 0, ""}
    end

    Runs.boundary_packages([], root, compile: compile)
    drain(:compiled)
  end

  defp sobelow(root, problems \\ fn _ -> [] end) do
    test = self()

    scan = fn dir, root, _argv ->
      project = Path.relative_to(dir, root)
      send(test, {:scanned, project})
      problems.(project)
    end

    outcome =
      try do
        Gatehouse.Sobelow.run([], root, scan)
      rescue
        error in Mix.Error -> {:raised, error.message}
      end

    {outcome, drain(:scanned)}
  end

  defp drain(tag, acc \\ []) do
    receive do
      {^tag, project} -> drain(tag, [project | acc])
    after
      0 -> Enum.sort(acc)
    end
  end

  defp passed_line?(step, project) do
    receive do
      {:mix_shell, :info, [line]} ->
        String.starts_with?(line, "#{step}: #{project} passed on its hash") or
          passed_line?(step, project)
    after
      0 -> false
    end
  end

  @tag scenario: "testing/FR-1125/S1"
  test "an unchanged package is printed passed on its hash by both steps", %{tmp_dir: root} do
    package(root, "a")
    package(root, "b")

    assert boundary(root) == ["packages/a", "packages/b"]
    assert {:ok, ["packages/a", "packages/b"]} = sobelow(root)

    write(root, "packages/a/lib/a.ex", "defmodule A do\n  def changed, do: 1\nend\n")

    assert boundary(root) == ["packages/a"]
    assert passed_line?("boundary.packages", "packages/b")
    assert {:ok, ["packages/a"]} = sobelow(root)
    assert passed_line?("sobelow", "packages/b")
  end

  @tag scenario: "testing/FR-1125/S2"
  test "a changed runtime path dependency reruns its dependent", %{tmp_dir: root} do
    package(root, "a")
    package(root, "b", ~s({:a, path: "../a"}))
    write(root, "packages/b/lib/b.ex", "defmodule B do\n  def go, do: A.call()\nend\n")
    assert boundary(root) == ["packages/a", "packages/b"]

    write(root, "packages/a/lib/a.ex", "defmodule A do\n  def call, do: 2\nend\n")

    assert boundary(root) == ["packages/a", "packages/b"]
  end

  @tag scenario: "testing/FR-1125/S3"
  test "a project with a finding records no pass", %{tmp_dir: root} do
    package(root, "a")
    finding = fn _project -> ["XSS at lib/a.ex:1: `raw(x)`"] end

    for _run <- 1..2 do
      assert {{:raised, message}, ["packages/a"]} = sobelow(root, finding)
      assert message =~ "XSS"
    end
  end

  @tag scenario: "testing/FR-1125/S4"
  test "a dev-only dependency enters only through the file mix.exs evaluates", %{tmp_dir: root} do
    package(root, "a")
    write(root, "packages/a/priv/mix/slot.exs", "# slot\n")
    write(root, "packages/a/lib/a/unused.ex", "defmodule A.Unused do\nend\n")

    package(
      root,
      "b",
      ~s({:a, path: "../a", only: [:dev, :test], runtime: false}),
      ~s[Code.require_file("../a/priv/mix/slot.exs", __DIR__)]
    )

    assert boundary(root) == ["packages/a", "packages/b"]
    assert {:ok, _} = sobelow(root)

    write(root, "packages/a/lib/a/unused.ex", "defmodule A.Unused do\n  def x, do: 1\nend\n")

    assert boundary(root) == ["packages/a"]
    assert passed_line?("boundary.packages", "packages/b")
    assert {:ok, ["packages/a"]} = sobelow(root)
    assert passed_line?("sobelow", "packages/b")

    write(root, "packages/a/priv/mix/slot.exs", "# slot, changed\n")

    assert boundary(root) == ["packages/a", "packages/b"]
    assert {:ok, ["packages/a"]} = sobelow(root)
  end

  @tag scenario: "testing/FR-1125/S4"
  test "a test-only dependency without runtime: false is narrow too", %{tmp_dir: root} do
    package(root, "a")
    write(root, "packages/a/lib/a/unused.ex", "defmodule A.Unused do\nend\n")
    package(root, "c", ~s({:a, path: "../a", only: :test}))

    assert boundary(root) == ["packages/a", "packages/c"]

    write(root, "packages/a/lib/a/unused.ex", "defmodule A.Unused do\n  def x, do: 1\nend\n")

    assert boundary(root) == ["packages/a"]
    assert passed_line?("boundary.packages", "packages/c")
  end

  @tag scenario: "testing/FR-1125/S5"
  test "sobelow ignores a runtime path dependency that boundary reads", %{tmp_dir: root} do
    package(root, "a")
    package(root, "b", ~s({:a, path: "../a"}))
    assert boundary(root) == ["packages/a", "packages/b"]
    assert {:ok, _} = sobelow(root)

    write(root, "packages/a/lib/a.ex", "defmodule A do\n  def call, do: 3\nend\n")

    assert {:ok, ["packages/a"]} = sobelow(root)
    assert boundary(root) == ["packages/a", "packages/b"]
  end

  # Fixture kernel: `r` (as lagrange_resource), `k` compiling against it, `s`
  # standing alone; the starter is built from `r` and `k`.
  defp kernel(root) do
    package(root, "r")
    package(root, "k", ~s({:r, path: "../r"}))
    package(root, "s")
  end

  defp alone(root, fail \\ []) do
    test = self()

    compile = fn project, _root, _env ->
      send(test, {:compiled, project})
      if project in fail, do: {project, 1, "error"}, else: {project, 0, ""}
    end

    starter = fn _root ->
      send(test, {:compiled, "starter"})
      :ok
    end

    outcome =
      try do
        Runs.boundary_packages([], root, compile: compile)
        Runs.starter(root, packages: ~w(r k), check: starter)
      rescue
        error in Mix.Error -> {:raised, error.message}
      end

    {outcome, drain(:compiled)}
  end

  @tag scenario: "testing/FR-1289/S1"
  test "one changed package compiles with its dependents, and the starter runs",
       %{tmp_dir: root} do
    kernel(root)
    assert {:ok, ["packages/k", "packages/r", "packages/s", "starter"]} = alone(root)

    write(root, "packages/r/lib/r.ex", "defmodule R do\n  def changed, do: 1\nend\n")

    assert {:ok, ["packages/k", "packages/r", "starter"]} = alone(root)
    assert passed_line?("boundary.packages", "packages/s")
  end

  @tag scenario: "testing/FR-1289/S2"
  test "a test-only change compiles nothing and skips the starter", %{tmp_dir: root} do
    kernel(root)
    assert {:ok, [_, _, _, "starter"]} = alone(root)

    write(root, "packages/r/test/r_test.exs", "# a test\n")

    # testing/FR-1306: nothing left to run is a pass earlier.
    assert {:earlier, []} = alone(root)
  end

  @tag scenario: "testing/FR-1289/S3"
  test "a failed compile records no pass", %{tmp_dir: root} do
    kernel(root)

    for _run <- 1..2 do
      assert {{:raised, message}, compiled} = alone(root, ["packages/r"])
      assert message =~ "packages/r: does not compile"
      assert "packages/r" in compiled
    end
  end

  @tag scenario: "testing/FR-1289/S4"
  test "--all compiles every package and runs the starter", %{tmp_dir: root} do
    kernel(root)
    assert {:ok, [_, _, _, "starter"]} = alone(root)

    prepush_all(fn ->
      assert {:ok, ["packages/k", "packages/r", "packages/s", "starter"]} = alone(root)
    end)
  end

  defp gettext(root) do
    test = self()

    check = fn _root, project ->
      send(test, {:extracted, project})
      []
    end

    Runs.catalogues(root, check: check)
    drain(:extracted)
  end

  defp catalogue(root, name) do
    package(root, name)
    write(root, "packages/#{name}/priv/gettext/default.pot", "msgid \"\"\nmsgstr \"\"\n")
  end

  @tag scenario: "testing/FR-1290/S1"
  test "gettext extracts only the package whose hash has no pass", %{tmp_dir: root} do
    catalogue(root, "a")
    catalogue(root, "b")
    package(root, "c")
    assert gettext(root) == ["packages/a", "packages/b"]

    write(root, "packages/a/lib/a.ex", "defmodule A do\n  def t, do: gettext(\"hi\")\nend\n")

    assert gettext(root) == ["packages/a"]
    assert passed_line?("gettext", "packages/b")
  end

  test "gettext re-extracts after a dependency's change only when the file names gettext",
       %{tmp_dir: root} do
    package(root, "r")
    package(root, "a", ~s({:r, path: "../r"}))
    write(root, "packages/a/priv/gettext/default.pot", "msgid \"\"\nmsgstr \"\"\n")
    assert gettext(root) == ["packages/a"]

    write(root, "packages/r/lib/r.ex", "defmodule R do\n  def n, do: 2\nend\n")
    assert gettext(root) == []

    write(
      root,
      "packages/r/lib/r.ex",
      "defmodule R do\n  defmacro t(m), do: quote(do: gettext(unquote(m)))\nend\n"
    )

    assert gettext(root) == ["packages/a"]
  end

  @tag scenario: "testing/FR-1290/S3"
  test "--all extracts every package's catalogue", %{tmp_dir: root} do
    catalogue(root, "a")
    catalogue(root, "b")
    assert gettext(root) == ["packages/a", "packages/b"]
    assert gettext(root) == []

    prepush_all(fn ->
      assert gettext(root) == ["packages/a", "packages/b"]
      assert openspec_check(root) == ["keyed", "whole"]
    end)
  end

  # Two process checks: `keyed` reads `openspec/**`, `whole` declares no paths.
  defp openspec_check(root, source \\ "build") do
    test = self()

    steps =
      for {name, paths} <- [{"keyed", ["openspec/**"]}, {"whole", nil}] do
        run = fn _argv ->
          send(test, {:checked, name})
          :ok
        end

        %Gatehouse.Step{name: name, paths: paths, run: run, fix: {:edit, "x"}}
      end

    Mix.Tasks.Openspec.Check.check(steps, root, source: source)
    drain(:checked)
  end

  @tag scenario: "testing/FR-1290/S2"
  test "an untouched spec tree passes its keyed checks earlier", %{tmp_dir: root} do
    write(root, "openspec/specs/a/spec.md", "# a\n")
    package(root, "a")
    assert openspec_check(root) == ["keyed", "whole"]

    write(root, "packages/a/lib/a.ex", "defmodule A do\n  def changed, do: 1\nend\n")
    assert openspec_check(root) == ["whole"]
    # Same tree, another check build: the verdict misses, the keyed check holds.
    assert openspec_check(root, "another build") == ["whole"]

    write(root, "openspec/specs/a/spec.md", "# a, edited\n")
    assert openspec_check(root) == ["keyed", "whole"]

    prepush = Enum.find(Ops.Gates.list(:prepush), &(&1.name == "openspec.check"))
    refute prepush.command =~ "--all"
  end

  test "a test-only edit skips the package; an unreadable dependency path and --all run it",
       %{tmp_dir: root} do
    package(root, "a")
    package(root, "b", ~s[{:a, path: Path.expand("../a", __DIR__)}])
    assert boundary(root) == ["packages/a", "packages/b"]

    write(root, "packages/a/test/a_test.exs", "# a test\n")
    assert boundary(root) == ["packages/b"]

    prepush_all(fn ->
      assert boundary(root) == ["packages/a", "packages/b"]
      assert {:ok, ["packages/a", "packages/b"]} = sobelow(root)
    end)
  end
end
