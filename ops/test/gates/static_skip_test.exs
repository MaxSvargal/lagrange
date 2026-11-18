# protects: testing/FR-1125 - boundary.packages and sobelow skip a project
# whose input hash already passed, and run every project it does not hold;
# testing/FR-1290 - gettext extracts only a package whose hash has no pass.
defmodule Ops.Gates.StaticSkipTest do
  # `mix prepush --all` is a VM-wide setting (`GATEHOUSE_ALL`).
  use ExUnit.Case, async: false

  alias Ops.Gates.Runs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    File.write!(Path.join(root, ".gatehouse.exs"), ~s([sobelow: [projects: "packages/*"]]\n))
    File.write!(Path.join(root, "mix.lock"), "%{}\n")
    {_, 0} = System.cmd("git", ["init", "-q"], cd: root)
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

  @tag scenario: "testing/FR-1290/S3"
  test "--all extracts every package's catalogue", %{tmp_dir: root} do
    catalogue(root, "a")
    catalogue(root, "b")
    assert gettext(root) == ["packages/a", "packages/b"]
    assert gettext(root) == []

    Gatehouse.ProjectKey.run_all()

    try do
      assert gettext(root) == ["packages/a", "packages/b"]
    after
      System.delete_env("GATEHOUSE_ALL")
    end
  end

  test "a test-only edit skips the package; an unreadable dependency path and --all run it",
       %{tmp_dir: root} do
    package(root, "a")
    package(root, "b", ~s[{:a, path: Path.expand("../a", __DIR__)}])
    assert boundary(root) == ["packages/a", "packages/b"]

    write(root, "packages/a/test/a_test.exs", "# a test\n")
    assert boundary(root) == ["packages/b"]

    Gatehouse.ProjectKey.run_all()

    try do
      assert boundary(root) == ["packages/a", "packages/b"]
      assert {:ok, ["packages/a", "packages/b"]} = sobelow(root)
    after
      System.delete_env("GATEHOUSE_ALL")
    end
  end
end
