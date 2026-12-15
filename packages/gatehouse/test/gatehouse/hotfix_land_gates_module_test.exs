# protects: Gatehouse.HotfixLand's rehearse step loads a product's own `gates:` module, which the
# compile step built in a child process, instead of crashing with UndefinedFunctionError.
# Plain ExUnit: the case is a fixture Mix project with a git remote and a beam on its compile path.
defmodule Gatehouse.HotfixLandGatesModuleTest do
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server and enters a fixture Mix project
  use ExUnit.Case, async: false

  alias Gatehouse.{Config, GitFixture, HotfixLand}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gates GatehouseHotfixFixtureGates
  @task Mix.Tasks.Lagrange.Loop

  setup do
    on_exit(fn ->
      for module <- [@gates, @task] do
        :code.purge(module)
        :code.delete(module)
      end
    end)
  end

  @tag scenario: "landing/FR-004/S1"
  test "the rehearse step reads the product's gates module from the project's compile path", %{
    tmp_dir: dir
  } do
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)

    GitFixture.repo!(seed, %{
      "mix.exs" => """
      defmodule GatehouseHotfixFixture.MixProject do
        use Mix.Project
        def project, do: [app: :gatehouse_hotfix_fixture, version: "0.1.0", deps: []]
      end
      """,
      ".gatehouse.exs" => "[gates: #{inspect(@gates)}]\n",
      ".gitignore" => "_build/\n"
    })

    remote = Path.join(dir, "remote.git")
    GitFixture.git!(dir, ["clone", "-q", "--bare", seed, remote])
    work = Path.join(dir, "work")
    GitFixture.git!(dir, ["clone", "-q", remote, work])
    GitFixture.git!(work, ["config", "user.name", "t"])
    GitFixture.git!(work, ["config", "user.email", "t@t"])
    GitFixture.git!(work, ["checkout", "-q", "-b", "hotfix/x"])
    GitFixture.put!(work, "a.txt", "a\n")
    GitFixture.commit!(work, "fix")

    # The `lagrange.loop` task comes from a dependency, already loaded.
    Code.compile_string("""
    defmodule #{inspect(@task)} do
      use Mix.Task
      def run(_argv), do: :ok
    end
    """)

    Config.put_scoped(:root, work)

    Mix.Project.in_project(:gatehouse_hotfix_fixture, work, fn _ ->
      # The compile step's child process left the gates module on disk only.
      ebin = Mix.Project.compile_path()
      File.mkdir_p!(ebin)

      [{@gates, beam}] =
        Code.compile_string("""
        defmodule #{inspect(@gates)} do
          def steps(_gate),
            do: [%Gatehouse.Step{name: "loop.rehearsal", fix: nil, run: fn _argv -> {:error, "stale"} end}]
        end
        """)

      :code.purge(@gates)
      :code.delete(@gates)
      File.write!(Path.join(ebin, "#{@gates}.beam"), beam)
      refute Code.ensure_loaded?(@gates)

      {:ok, opts} = HotfixLand.parse(~w(--skip-tests --dry-run))

      assert Config.with_scoped(:mix, "true", fn -> HotfixLand.run(work, opts) end) == :ok
      assert "rehearse: no record changed" in lines()
    end)
  end

  defp lines do
    receive do
      {:mix_shell, :info, [line]} -> String.split(line, "\n") ++ lines()
    after
      0 -> []
    end
  end
end
