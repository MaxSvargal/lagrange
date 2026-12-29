defmodule Gatehouse.CodeLinks.CompileTest do
  # protects: testing/FR-12202, a compile that leaves no record widens every selection
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinks
  alias Gatehouse.CodeLinks.Record
  alias Gatehouse.Tests.{Affected, Closure, Lanes, Store}

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @ebin Path.dirname(to_string(:code.which(Gatehouse.Tests.Recorder)))

  @env [
    {"MIX_ENV", "test"},
    {"MIX_DEPS_PATH", nil},
    {"MIX_BUILD_PATH", nil},
    {"MIX_BUILD_ROOT", nil}
  ]

  defp project!(root, files, opts \\ []) do
    files =
      Map.put(files, "mix.exs", """
      defmodule Scratch.MixProject do
        use Mix.Project
        def project, do: [app: :scratch, version: "0.1.0", deps: []]
      end
      """)

    for {path, body} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), body)
    end

    if opts[:git] != false,
      do: {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
  end

  defp records(root) do
    dir = CodeLinks.dir(Store.default(root))

    dir
    |> File.ls!()
    |> Enum.map(&(dir |> Path.join(&1) |> File.read!() |> :erlang.binary_to_term()).file)
    |> Enum.sort()
  end

  @tag scenario: "testing/FR-12202/S3"
  test "a file the step compiles and a test file a run loads have one record each", %{
    tmp_dir: root
  } do
    project!(root, %{
      ".gitignore" => "_build\ndeps\n",
      "lib/a.ex" => "defmodule A do\n  def run, do: :ok\nend\n",
      "test/test_helper.exs" => """
      Code.prepend_path(#{inspect(@ebin)})
      Gatehouse.Tests.Recorder.attach()
      Code.require_file("support/fixture.exs", __DIR__)
      A.run()
      ExUnit.start()
      """,
      "test/support/fixture.exs" => "defmodule Fixture do\n  def run, do: A.run()\nend\n",
      "test/a_test.exs" => """
      defmodule ATest do
        use ExUnit.Case
        test "a", do: assert(Fixture.run() == :ok)
      end
      """
    })

    store = Store.default(root)
    selection = root |> Closure.build() |> then(&Affected.selection(&1, store, &1.tests))
    lanes = [{"scratch", "", [], [{"GATEHOUSE_TEST_PASSES", selection.run} | @env]}]

    Lanes.compile_lane_dirs(lanes, root, nil, 1)
    assert records(root) == ["lib/a.ex"]

    assert :ok = Lanes.run(lanes, selection, root: root, compile: false)

    assert records(root) ==
             [
               "lib/a.ex",
               "mix.exs",
               "test/a_test.exs",
               "test/support/fixture.exs",
               "test/test_helper.exs"
             ]

    assert %{"test/a_test.exs" => record, "test/test_helper.exs" => helper} =
             Record.read(root, CodeLinks.dir(store), ["test/a_test.exs", "test/test_helper.exs"])

    assert {{ATest, {:"test a", 1}}, :call, {Fixture, {:run, 0}}, 3} in record.links
    assert {{nil, :body}, :call, {Gatehouse.Tests.Recorder, {:attach, 0}}, 2} in helper.links
    assert {{nil, :body}, :call, {A, {:run, 0}}, 4} in helper.links
    assert %Record{modules: [], deps: []} = helper
  end

  @tag scenario: "testing/FR-12202/S3"
  test "a helper that defines a module has no record", %{tmp_dir: root} do
    project!(root, %{
      ".gitignore" => "_build\ndeps\n",
      "lib/a.ex" => "defmodule A do\n  def run, do: :ok\nend\n",
      "test/test_helper.exs" => """
      Code.prepend_path(#{inspect(@ebin)})
      Gatehouse.Tests.Recorder.attach()

      defmodule Fixture do
        def run, do: A.run()
      end

      ExUnit.start()
      """,
      "test/a_test.exs" => """
      defmodule ATest do
        use ExUnit.Case
        test "a", do: assert(Fixture.run() == :ok)
      end
      """
    })

    store = Store.default(root)
    selection = root |> Closure.build() |> then(&Affected.selection(&1, store, &1.tests))
    lanes = [{"scratch", "", [], [{"GATEHOUSE_TEST_PASSES", selection.run} | @env]}]
    assert :ok = Lanes.run(lanes, selection, root: root, compile: false)
    assert "test/a_test.exs" in records(root)
    refute "test/test_helper.exs" in records(root)
  end

  test "a tracer that fails names the file and the compile passes", %{tmp_dir: root} do
    project!(root, %{
      "lib/a.ex" => """
      defmodule A do
        :ets.delete(Gatehouse.CodeLinks.Tracer)
        def run, do: String.length("a")
      end
      """
    })

    assert {output, 0} = CodeLinks.compile(["mix", "compile"], root: root, cd: root, env: @env)
    assert output =~ ~r"code links: \S*lib/a.ex has no record: "
    assert File.regular?(Path.join(root, "_build/test/lib/scratch/ebin/Elixir.A.beam"))
    refute File.dir?(CodeLinks.dir(Store.default(root)))
  end

  test "a tree outside git compiles untraced and in silence" do
    Gatehouse.TempPath.with_path("gatehouse-no-git", fn root ->
      project!(root, %{"lib/a.ex" => "defmodule A do\n  def run, do: :ok\nend\n"}, git: false)

      # A VM of its own, for what the calling VM prints is seen only from outside.
      script = """
      {output, status} = Gatehouse.CodeLinks.compile(["mix", "compile"], #{inspect(root: root, cd: root, env: @env)})
      IO.write(output)
      System.halt(status)
      """

      ebins = Path.wildcard(Path.join(Mix.Project.build_path(), "lib/*/ebin"))
      args = Enum.flat_map(ebins, &["-pa", &1]) ++ ["-e", script]

      assert {output, 0} =
               System.cmd("elixir", args,
                 cd: root,
                 env: Gatehouse.Tests.ChildEnv.env(),
                 stderr_to_stdout: true
               )

      assert output =~ "Generated scratch app"
      refute output =~ "code links"
      refute output =~ "fatal"
    end)
  end
end
