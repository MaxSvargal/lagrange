defmodule Gatehouse.Tests.RecordedSuitesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.{Affected, Closure, Lanes, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000
  @ebin Path.dirname(to_string(:code.which(Gatehouse.Tests.Recorder)))
  @attach "Code.prepend_path(#{inspect(@ebin)})\nGatehouse.Tests.Recorder.attach()\n"

  defp project(root, helper, b_passes?) do
    files = %{
      "mix.exs" => """
      defmodule Scratch.MixProject do
        use Mix.Project
        def project, do: [app: :scratch, version: "0.1.0", deps: []]
      end
      """,
      ".gitignore" => "_build\ndeps\n",
      "test/test_helper.exs" => helper <> "ExUnit.start()\n",
      "test/a_test.exs" => """
      defmodule ATest do
        use ExUnit.Case
        test "a", do: assert(true)
      end
      """,
      "test/b_test.exs" => """
      defmodule BTest do
        use ExUnit.Case
        test "b", do: assert(#{b_passes?})
      end
      """
    }

    for {path, body} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), body)
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    root
  end

  defp run_lane(root) do
    store = Store.default(root)
    graph = Closure.build(root)
    selection = Affected.selection(graph, store, graph.tests)

    env = [
      {"GATEHOUSE_TEST_PASSES", selection.run},
      {"MIX_ENV", "test"},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil}
    ]

    Lanes.run([{"scratch", "", [], env}], selection, root: root, compile: false)
  end

  @tag scenario: "testing/FR-1040/S2"
  test "testing/FR-1040/S2 a green lane whose helper leaves the recorder out fails, naming it", %{
    tmp_dir: tmp
  } do
    root = project(tmp, "", true)

    error = assert_raise Mix.Error, fn -> run_lane(root) end
    assert error.message =~ "recorded no pass or skip"
    assert error.message =~ "scratch: test/test_helper.exs"
  end

  @tag scenario: "testing/FR-1040/S3"
  test "testing/FR-1040/S3 a second run after a failure selects only the failed file", %{
    tmp_dir: tmp
  } do
    root = project(tmp, @attach, false)

    assert_raise Mix.Error, ~r/the suite failed in: scratch/, fn -> run_lane(root) end

    assert {:run, %{tests: ["test/b_test.exs"]}} =
             Affected.select(root, [], store: Store.default(root))
  end

  test "a green lane whose helper attaches the recorder passes and records every file", %{
    tmp_dir: tmp
  } do
    root = project(tmp, @attach, true)

    assert :ok = run_lane(root)
    assert :none = Affected.select(root, [], store: Store.default(root))
  end
end
