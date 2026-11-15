defmodule Gatehouse.Tests.LanesOneCompileTest do
  @moduledoc "`testing/FR-1229`: the lanes of one directory share one compile."
  # protects: no shard of a lane directory writes the consolidated protocols another shard reads
  # Sync: node_global -- it swaps the node's Mix.shell.
  use ExUnit.Case, async: false

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 600_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The modification time the first shard to start gives every consolidated
  # protocol; a shard that consolidates again writes the time of now.
  @marked 1_000_000_000

  setup %{tmp_dir: root} do
    {_, 0} = System.cmd("git", ["init", "-q"], cd: root)
    File.write!(Path.join(root, ".gitignore"), "_build/\nmarks/\n")
    project(root)
    %{root: root}
  end

  # A path dependency that defines a protocol and an app that implements
  # it, with 8 test files: 4 for each of two ranks.
  defp project(root) do
    File.mkdir_p!(Path.join(root, "dep/lib"))
    File.mkdir_p!(Path.join(root, "app/lib"))
    File.mkdir_p!(Path.join(root, "app/test"))

    File.write!(Path.join(root, "dep/mix.exs"), """
    defmodule Dep.MixProject do
      use Mix.Project

      def project, do: [app: :dep, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(root, "app/mix.exs"), """
    defmodule App.MixProject do
      use Mix.Project

      def project,
        do: [app: :app, version: "0.1.0", elixir: "~> 1.17", deps: [{:dep, path: "../dep"}]]
    end
    """)

    File.write!(Path.join(root, "app/test/test_helper.exs"), """
    # The first shard to start marks every consolidated protocol's time.
    if File.mkdir(System.fetch_env!("ONE_COMPILE_MARK")) == :ok do
      for beam <- Path.wildcard(Path.join(Mix.Project.consolidation_path(), "*.beam")),
          do: File.touch!(beam, #{@marked})
    end

    ExUnit.start()
    """)

    for rank <- ~w(r4 r5), file <- 1..4 do
      path = Path.join(root, "app/test/#{rank}/shape_#{file}_test.exs")
      File.mkdir_p!(Path.dirname(path))

      File.write!(path, """
      defmodule App.Shape#{String.upcase(rank)}#{file}Test do
        use ExUnit.Case, async: true

        test "the protocol dispatches on its consolidated build" do
          assert Protocol.consolidated?(Dep.Shape)
          assert Dep.Shape.area(%App.Square{side: 3}) == 9
        end

        # A suite that runs a Mix task in-process from another directory, as
        # gatehouse's own graph step does: the lane's compile already ran, so
        # it is a no-op and leaves the build on the code path.
        test "an in-process compile from another directory keeps the build loaded" do
          File.cd!(System.tmp_dir!(), fn -> Mix.Task.run("compile") end)
          assert Code.ensure_loaded?(App.Late)
        end
      end
      """)
    end

    File.write!(Path.join(root, "app/lib/late.ex"), """
    defmodule App.Late do
      @moduledoc "Loaded by no test before the in-process compile."
    end
    """)

    edit(root, 0)
  end

  # A new protocol function and its implementation, so the build is stale
  # as it is on every new tree a gate runs.
  defp edit(root, run) do
    File.write!(Path.join(root, "dep/lib/shape.ex"), """
    defprotocol Dep.Shape do
      def area(shape)
      def run_#{run}(shape)
    end
    """)

    File.write!(Path.join(root, "app/lib/square.ex"), """
    defmodule App.Square do
      defstruct side: 1

      defimpl Dep.Shape do
        def area(%{side: side}), do: side * side
        def run_#{run}(_shape), do: #{run}
      end
    end
    """)
  end

  # Partitions of rank r4 and of rank r5 of one directory, side by side.
  defp shards(mark) do
    for rank <- ~w(r4 r5), partition <- 1..4 do
      {"app-#{rank}-#{partition}of4", "app", ["--partitions", "4", "test/#{rank}"],
       [
         {"MIX_ENV", "test"},
         {"MIX_TEST_PARTITION", "#{partition}"},
         {"ONE_COMPILE_MARK", mark}
       ]}
    end
  end

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  defp consolidated(root) do
    Path.wildcard(Path.join(root, "app/_build/test/lib/app/consolidated/*.beam"))
  end

  @tag scenario: "testing/FR-1229/S3"
  test "the shards of one directory share one compile", %{root: root} do
    for run <- 1..20 do
      edit(root, run)
      mark = Path.join(root, "marks/#{run}")
      File.mkdir_p!(Path.dirname(mark))

      result =
        try do
          Lanes.run(shards(mark), nil, root: root, compile: false, alone_reruns: 0)
        rescue
          error in Mix.Error -> {:raised, Exception.message(error)}
        end

      output = Enum.join(shell_lines(), "\n")

      assert result == :ok, "run #{run}: #{inspect(result)}\n#{output}"
      refute output =~ "File.Error", "run #{run}:\n#{output}"
      refute output =~ "Error loading module", "run #{run}:\n#{output}"

      assert [_ | _] = beams = consolidated(root)

      for beam <- beams do
        assert File.stat!(beam, time: :posix).mtime == @marked,
               "run #{run}: #{Path.basename(beam)} was written after the first shard started"
      end
    end
  end

  @tag scenario: "testing/FR-1229/S4"
  test "a directory that does not compile starts no shard", %{root: root} do
    File.write!(Path.join(root, "app/lib/broken.ex"), """
    defmodule App.Broken do
      def call, do: not_defined_here()
    end
    """)

    mark = Path.join(root, "marks/broken")
    File.mkdir_p!(Path.dirname(mark))

    error =
      assert_raise Mix.Error, fn ->
        Lanes.run(shards(mark), nil, root: root, compile: false, alone_reruns: 0)
      end

    message = Exception.message(error)
    assert message =~ "no lane started"
    assert message =~ ~r/^app:$/m
    assert message =~ "not_defined_here"
    refute File.exists?(mark), "a shard of app started after its directory failed to compile"
  end
end
