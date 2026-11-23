defmodule Gatehouse.Tests.HostDifferenceTest do
  @moduledoc "`testing/FR-1500`: a test that fails alone names how its host differs."
  # protects: a fails-alone report names the host differences from the last pass of the file and never a variable's value
  use ExUnit.Case, async: false

  alias Gatehouse.Tests.{HostEnvironment, Lanes, Store}

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @file_path "demo/test/demo_test.exs"
  @secret "host-difference-secret-value-4417"

  setup %{tmp_dir: root} do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    System.put_env("HOST_DIFFERENCE_PROBE", @secret)
    on_exit(fn -> System.delete_env("HOST_DIFFERENCE_PROBE") end)
    %{root: root, reruns: Lanes.alone_reruns(nil)}
  end

  defp app(root, name, test_body) do
    File.mkdir_p!(Path.join(root, "#{name}/test"))

    File.write!(Path.join(root, "#{name}/mix.exs"), """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project

      def project, do: [app: :#{name}, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(root, "#{name}/test/test_helper.exs"), "ExUnit.start()\n")

    File.write!(Path.join(root, "#{name}/test/#{name}_test.exs"), """
    defmodule #{Macro.camelize(name)}.DemoTest do
      use ExUnit.Case, async: true

      #{test_body}
    end
    """)

    [{name, name, [], [{"MIX_ENV", "test"}]}]
  end

  defp failing(root), do: app(root, "demo", ~s|test "red", do: flunk("red here")|)

  defp report(root, lanes, reruns) do
    error =
      assert_raise Mix.Error, fn ->
        Lanes.run(lanes, nil, root: root, compile: false, alone_reruns: reruns)
      end

    error.message
  end

  @tag subject: "testing/FR-1500/S1"
  test "testing/FR-1500/S1 the report names a variable set only on the passing machine", %{
    root: root,
    reruns: reruns
  } do
    lanes = failing(root)
    passing = root |> HostEnvironment.capture() |> Map.update!(:env_names, &["DEMO_MODE" | &1])
    store = Store.default(root)
    Store.record_environment(store, @file_path, passing)

    message = report(root, lanes, reruns)

    assert message =~ "fails alone"
    assert message =~ "environment variable set only on the passing machine: DEMO_MODE"
    refute message =~ @secret
    assert store |> Path.dirname() |> File.ls!() |> Enum.any?()

    for path <- Path.wildcard(Path.join(Path.dirname(store), "**/*")), File.regular?(path) do
      refute File.read!(path) =~ @secret
    end
  end

  @tag subject: "testing/FR-1500/S2"
  test "testing/FR-1500/S2 no recorded pass of the file, no difference line", %{
    root: root,
    reruns: reruns
  } do
    message = report(root, failing(root), reruns)

    assert message =~ "fails alone"
    refute message =~ "host differs"
  end

  @ebin Path.dirname(to_string(:code.which(Gatehouse.Tests.Recorder)))

  test "a passing run records its environment by variable names", %{root: root} do
    helper =
      "Code.prepend_path(#{inspect(@ebin)})\nGatehouse.Tests.Recorder.attach()\nExUnit.start()\n"

    files = %{
      "mix.exs" =>
        "defmodule Scratch.MixProject do\n  use Mix.Project\n  def project, do: [app: :scratch, version: \"0.1.0\", deps: []]\nend\n",
      "test/test_helper.exs" => helper,
      "test/demo_test.exs" =>
        "defmodule DemoTest do\n  use ExUnit.Case\n  test \"a\", do: assert(true)\nend\n"
    }

    for {path, body} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), body)
    end

    store = Store.default(root)
    graph = Gatehouse.Tests.Closure.build(root)
    selection = Gatehouse.Tests.Affected.selection(graph, store, graph.tests)

    env = [
      {"GATEHOUSE_TEST_PASSES", selection.run},
      {"MIX_ENV", "test"},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil}
    ]

    assert :ok = Lanes.run([{"scratch", "", [], env}], selection, root: root, compile: false)

    recorded = Store.environment(store, "test/demo_test.exs")
    assert "HOST_DIFFERENCE_PROBE" in recorded.env_names
    refute inspect(recorded) =~ @secret
  end
end
