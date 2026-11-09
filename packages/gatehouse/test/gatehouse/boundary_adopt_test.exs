defmodule Gatehouse.BoundaryAdoptTest do
  use ExUnit.Case, async: true

  alias Gatehouse.BoundaryAdopt

  @boundary Path.expand("../../../../deps/boundary", __DIR__)

  describe "unclassified/2" do
    @tag scenario: "verification/FR-092/S1"
    test "reads the project's warnings and skips those of a dependency" do
      output = """
      ==> boundary
      warning: Boundary.Thing is not included in any boundary
        lib/boundary/thing.ex:0

      ==> scratch
      Compiling 3 files (.ex)

      warning: Scratch is not included in any boundary
        lib/scratch.ex:0

      warning: Mix.Tasks.Scratch.Run is not included in any boundary
        lib/mix/tasks/scratch.run.ex:0
      """

      assert BoundaryAdopt.unclassified(output, "scratch") == [
               {"Scratch", "lib/scratch.ex"},
               {"Mix.Tasks.Scratch.Run", "lib/mix/tasks/scratch.run.ex"}
             ]

      assert BoundaryAdopt.unclassified(
               "warning: A is not included in any boundary\n  lib/a.ex:0\n",
               "x"
             ) ==
               [{"A", "lib/a.ex"}]
    end
  end

  @sources %{
    "lib/scratch.ex" => "defmodule Scratch do\nend\n",
    "lib/scratch/a.ex" => "defmodule Scratch.A do\n  defmodule Inner do\n  end\nend\n",
    "lib/scratch/b/c.ex" => "defmodule Scratch.B.C do\nend\n",
    "lib/other/one.ex" => "defmodule Other.One do\nend\n",
    "lib/other/two.ex" => "defmodule Other.Two do\nend\n",
    "lib/mix/tasks/scratch.run.ex" => "defmodule Mix.Tasks.Scratch.Run do\n  use Mix.Task\nend\n"
  }

  defp unclassified(sources) do
    for {file, text} <- sources,
        [_, module] <- Regex.scan(~r/defmodule ([\w.]+) do/, text),
        do: {if(module == "Inner", do: "Scratch.A.Inner", else: module), file}
  end

  describe "plan/3" do
    @tag scenario: "verification/FR-092/S1"
    test "one opt-out per root, one per stray, classify_to for a task" do
      plan = BoundaryAdopt.plan(unclassified(@sources), @sources)

      assert Enum.map(plan.edits, &{&1.module, &1.kind, &1.target}) == [
               {"Mix.Tasks.Scratch.Run", :task, "Scratch"},
               {"Other.One", :stray, nil},
               {"Other.Two", :stray, nil},
               {"Scratch", :root, nil}
             ]

      assert Enum.find(plan.edits, &(&1.module == "Scratch")).covers == 4
      assert plan.unplaced == []
      assert plan.hints == [{"Other", 2}]
    end

    @tag scenario: "verification/FR-092/S1"
    test "a task joins the context its name carries, else the largest root" do
      sources = %{
        "lib/a.ex" => "defmodule App.Accounts do\nend\ndefmodule App.Accounts.User do\nend\n",
        "lib/b.ex" =>
          "defmodule App.Engine do\nend\ndefmodule App.Engine.X do\nend\ndefmodule App.Engine.Y do\nend\n",
        "lib/t.ex" =>
          "defmodule Mix.Tasks.App.Accounts.Grant do\nend\ndefmodule Mix.Tasks.App.Migrate do\nend\ndefmodule Mix.Tasks.Unrelated do\nend\n"
      }

      plan = BoundaryAdopt.plan(unclassified(sources), sources)
      targets = for %{kind: :task} = edit <- plan.edits, into: %{}, do: {edit.module, edit.target}

      assert targets == %{
               "Mix.Tasks.App.Accounts.Grant" => "App.Accounts",
               "Mix.Tasks.App.Migrate" => "App.Engine",
               "Mix.Tasks.Unrelated" => "App.Engine"
             }
    end

    @tag scenario: "verification/FR-092/S1"
    test "a task classifies to a boundary the project already declares" do
      sources = %{
        "lib/a.ex" => "defmodule App do\n  use Boundary, check: [in: false, out: false]\nend\n",
        "lib/t.ex" => "defmodule Mix.Tasks.App.Run do\nend\n"
      }

      plan = BoundaryAdopt.plan([{"Mix.Tasks.App.Run", "lib/t.ex"}], sources)

      assert [%{module: "Mix.Tasks.App.Run", target: "App"}] = plan.edits
    end

    @tag scenario: "verification/FR-092/S3"
    test "a module with no editable defmodule is listed, and its file gets no edit" do
      sources = %{
        "lib/made.ex" => "for name <- [Weird.Made] do\n  defmodule name do\n  end\nend\n",
        "lib/short.ex" => "defmodule Weird.Short, do: def(hi, do: :ok)\n"
      }

      plan =
        BoundaryAdopt.plan(
          [{"Weird.Made", "lib/made.ex"}, {"Weird.Short", "lib/short.ex"}],
          sources
        )

      assert plan.edits == []

      assert [{"Weird.Made", "lib/made.ex", _}, {"Weird.Short", "lib/short.ex", _}] =
               plan.unplaced
    end

    @tag scenario: "verification/FR-092/S3"
    test "an Ash domain root takes the wrapper form, or is listed when there is none" do
      text = """
      defmodule App.Engine do
        @moduledoc "x"
        use Ash.Domain,
          extensions: [AshJsonApi.Domain]

        resources do
        end
      end
      """

      sources = %{"lib/engine.ex" => text, "lib/x.ex" => "defmodule App.Engine.X do\nend\n"}
      found = [{"App.Engine", "lib/engine.ex"}, {"App.Engine.X", "lib/x.ex"}]

      plan = BoundaryAdopt.plan(found, sources, wrapper: "Lagrange.Domain")

      assert BoundaryAdopt.apply_edits(text, plan.edits) == """
             defmodule App.Engine do
               @moduledoc "x"
               use Lagrange.Domain,
                 ash: [extensions: [AshJsonApi.Domain]],
                 boundary: [check: [in: false, out: false]]

               resources do
               end
             end
             """

      assert %{edits: [], unplaced: [{"App.Engine", "lib/engine.ex", reason}]} =
               BoundaryAdopt.plan(found, sources)

      assert reason =~ "Ash.Domain"

      resource = %{"lib/r.ex" => "defmodule R do\n  use Ash.Resource\nend\n"}

      assert %{edits: [], unplaced: [{"R", "lib/r.ex", _}]} =
               BoundaryAdopt.plan([{"R", "lib/r.ex"}], resource, wrapper: "Lagrange.Domain")
    end
  end

  describe "plan/3 against other projects' roots" do
    @tag scenario: "verification/FR-092/S4"
    test "a shared root is not hinted where a checked boundary already sits under it" do
      sources = %{
        "lib/a.ex" => "defmodule Ns.A do\nend\n",
        "lib/b.ex" => "defmodule Ns.B do\nend\n"
      }

      found = [{"Ns.A", "lib/a.ex"}, {"Ns.B", "lib/b.ex"}]

      assert BoundaryAdopt.plan(found, sources).hints == [{"Ns", 2}]

      kept = "defmodule Ns.Live.Kept do\n  use Boundary, deps: []\nend\n"
      assert BoundaryAdopt.plan(found, Map.put(sources, "lib/k.ex", kept)).hints == []
    end

    @tag scenario: "verification/FR-092/S4"
    test "a classify_to naming no boundary of the project is listed, left unedited" do
      sources = %{
        "lib/root.ex" => "defmodule App do\n  use Boundary, top_level?: true\nend\n",
        "lib/t.ex" =>
          "defmodule Mix.Tasks.App.Run do\n  use Boundary, classify_to: Elsewhere\nend\n"
      }

      plan = BoundaryAdopt.plan([], sources)

      assert [{"Mix.Tasks.App.Run", "lib/t.ex", reason}] = plan.unplaced
      assert reason =~ "classify_to Elsewhere names no boundary"
      assert plan.edits == []
    end
  end

  describe "apply_edits/2" do
    @tag scenario: "verification/FR-092/S1"
    test "writes each declaration under its defmodule at the module's indentation" do
      text = """
      if Mix.env() == :test do
        defmodule Stray do
          @moduledoc false
        end
      end

      defmodule Mix.Tasks.Root.Run do
        use Mix.Task
      end
      """

      sources = %{"lib/a.ex" => text}

      plan =
        BoundaryAdopt.plan(
          [{"Stray", "lib/a.ex"}, {"Mix.Tasks.Root.Run", "lib/a.ex"}],
          sources
        )

      assert BoundaryAdopt.apply_edits(text, plan.edits) == """
             if Mix.env() == :test do
               defmodule Stray do
                 @moduledoc false
                 use Boundary, top_level?: true, check: [in: false, out: false]
               end
             end

             defmodule Mix.Tasks.Root.Run do
               use Boundary, classify_to: Stray
               use Mix.Task
             end
             """
    end
  end

  describe "apply_edits/2 after a heredoc moduledoc" do
    @tag scenario: "verification/FR-092/S1"
    test "writes the declaration below the whole @moduledoc" do
      text = """
      defmodule Stray do
        @moduledoc \"\"\"
        Many lines.

        defmodule Shown do
        end
        \"\"\"
        def f, do: 1
      end
      """

      plan = BoundaryAdopt.plan([{"Stray", "lib/a.ex"}], %{"lib/a.ex" => text})

      assert BoundaryAdopt.apply_edits(text, plan.edits) == """
             defmodule Stray do
               @moduledoc \"\"\"
               Many lines.

               defmodule Shown do
               end
               \"\"\"
               use Boundary, top_level?: true, check: [in: false, out: false]
               def f, do: 1
             end
             """
    end
  end

  describe "enable/1" do
    @mix_exs """
    defmodule App.MixProject do
      use Mix.Project

      def project do
        [
          app: :app,
          deps: deps()
        ]
      end

      defp deps do
        [
          {:jason, "~> 1.0"}
        ]
      end
    end
    """

    @tag scenario: "verification/FR-092/S2"
    test "adds the compiler and the dependency once" do
      {text, changes} = BoundaryAdopt.enable(@mix_exs)

      assert changes == [:compiler, :dependency]
      assert text =~ "      compilers: [:boundary | Mix.compilers()],\n      deps: deps()"
      assert text =~ "      {:boundary, \"~> 0.10\", runtime: false},\n      {:jason"
      assert BoundaryAdopt.enable(text) == {text, []}
    end

    @tag scenario: "verification/FR-092/S1"
    test "joins existing compilers and a one-line deps list" do
      text = """
      def project, do: [compilers: [:phoenix] ++ Mix.compilers(), deps: deps()]
      defp deps do
        [{:ex_doc, "~> 0.34"}]
      end
      """

      {enabled, [:compiler, :dependency]} = BoundaryAdopt.enable(text)

      assert enabled =~ "compilers: [:boundary, :phoenix] ++ Mix.compilers()"
      assert enabled =~ ~s([{:boundary, "~> 0.10", runtime: false}, {:ex_doc, "~> 0.34"}])
      assert {:ok, _} = Code.string_to_quoted(enabled)
    end
  end

  describe "run/2 on a scratch project" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @describetag timeout: 600_000

    defp project(dir, files) do
      File.write!(Path.join(dir, "mix.exs"), """
      defmodule Scratch.MixProject do
        use Mix.Project

        def project do
          [
            app: :scratch,
            version: "0.0.0",
            elixirc_paths: elixirc_paths(Mix.env()),
            deps: deps()
          ]
        end

        defp elixirc_paths(:test), do: ["lib", "test/support"]
        defp elixirc_paths(_), do: ["lib"]

        defp deps do
          [{:boundary, path: "#{@boundary}", runtime: false}]
        end
      end
      """)

      for {path, text} <- files do
        File.mkdir_p!(Path.dirname(Path.join(dir, path)))
        File.write!(Path.join(dir, path), text)
      end

      dir
    end

    defp env(dir),
      do: [
        {"MIX_BUILD_PATH", Path.join(dir, "_build")},
        {"MIX_DEPS_PATH", Path.join(dir, "deps")}
      ]

    defp tree(dir) do
      for path <-
            Enum.flat_map(
              ~w(mix.exs lib/**/*.ex test/**/*.ex),
              &Path.wildcard(Path.join(dir, &1))
            ),
          into: %{},
          do: {path, File.read!(path)}
    end

    @files %{
      "lib/scratch.ex" => "defmodule Scratch do\nend\n",
      "lib/scratch/a.ex" => "defmodule Scratch.A do\nend\n",
      "lib/scratch/b/c.ex" => "defmodule Scratch.B.C do\nend\n",
      "lib/one.ex" => "defmodule One do\nend\n",
      "lib/two/thing.ex" => "defmodule Two.Thing do\nend\n",
      "lib/mix/tasks/scratch.run.ex" =>
        "defmodule Mix.Tasks.Scratch.Run do\n  use Mix.Task\n  def run(_), do: :ok\nend\n",
      "test/support/case.ex" => "defmodule Support.Case do\nend\n"
    }

    @tag scenario: ["verification/FR-092/S1", "verification/FR-092/S2"]
    test "the project compiles clean in dev and test, and a second run changes nothing",
         %{tmp_dir: dir} do
      project(dir, @files)

      assert {:ok, result} = BoundaryAdopt.run(dir, env: env(dir))
      assert result.remaining == []
      assert result.unplaced == []
      assert "Support.Case" in Enum.map(result.edits, & &1.module)
      assert File.read!(Path.join(dir, "mix.exs")) =~ "compilers: [:boundary | Mix.compilers()]"

      for mix_env <- ~w(dev test) do
        {out, 0} =
          System.cmd("mix", ["compile", "--force"],
            cd: dir,
            env: [{"MIX_ENV", mix_env} | env(dir)],
            stderr_to_stdout: true
          )

        refute out =~ "not included in any boundary", "#{mix_env}:\n#{out}"
      end

      adopted = tree(dir)

      assert {:ok, again} = BoundaryAdopt.run(dir, env: env(dir))
      assert again.edits == [] and again.mix_exs == [] and again.remaining == []
      assert tree(dir) == adopted
    end

    @tag scenario: "verification/FR-092/S3"
    test "a module it cannot place is listed with its path and its file is untouched",
         %{tmp_dir: dir} do
      made = "for name <- [Weird.Made] do\n  defmodule name do\n    def hi, do: :ok\n  end\nend\n"

      project(dir, Map.put(@files, "lib/made.ex", made))

      assert {:ok, result} = BoundaryAdopt.run(dir, env: env(dir))
      assert [{"Weird.Made", "lib/made.ex", _}] = result.unplaced
      assert result.remaining == [{"Weird.Made", "lib/made.ex"}]
      assert File.read!(Path.join(dir, "lib/made.ex")) == made
      assert BoundaryAdopt.render(result) =~ "lib/made.ex  Weird.Made"
    end

    @tag scenario: "verification/FR-092/S2"
    test "a dry run prints the plan and leaves the tree as it was", %{tmp_dir: dir} do
      project(dir, @files)
      before = tree(dir)

      assert {:ok, result} = BoundaryAdopt.run(dir, env: env(dir), dry_run: true)
      assert length(result.edits) == 5
      assert tree(dir) == before
      assert BoundaryAdopt.render(result) =~ "lib/one.ex  One  stray"
    end
  end
end
