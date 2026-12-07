# protects: verification/FR-1101 FR-1290 - the shipped pre-commit hook
# formats a fully staged Elixir file, never stages an unstaged edit, and
# starts no `mix` when no Elixir file is staged; its `mix format` compiles
# nothing (`format-a-commit-without-compiling-the-dev-env`); it formats,
# checks and stages only the formatter's inputs, in a merge commit too, and
# commits every other staged file as staged.
defmodule Gatehouse.GithooksPreCommitTest do
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @author ["-c", "user.name=t", "-c", "user.email=t@t"]
  @unformatted "defmodule A do\ndef a(  x ),do:   x\nend\n"

  # A Mix project whose hooks are the ones gatehouse ships, and a `mix`
  # first on the PATH that records each call before running the real one.
  defp fixture(root) do
    project = Path.join(root, "project")
    File.mkdir_p!(project)
    git!(project, ["init", "-q", "-b", "main"])
    :ok = Gatehouse.Githooks.install(project)

    put!(project, "mix.exs", """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0"]
    end
    """)

    put!(project, ".formatter.exs", ~s([inputs: ["*.exs", "lib/**/*.ex"]]\n))
    put!(project, "README.md", "# Fixture\n")
    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", "Base"])

    bin = Path.join(root, "bin")
    calls = Path.join(root, "mix-calls")

    put!(
      bin,
      "mix",
      "#!/bin/sh\necho \"$*\" >> '#{calls}'\nexec '#{System.find_executable("mix")}' \"$@\"\n"
    )

    File.chmod!(Path.join(bin, "mix"), 0o755)

    %{project: project, bin: bin, calls: calls}
  end

  defp commit(%{project: project, bin: bin}) do
    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"GATEHOUSE_ACTOR", nil},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil},
      {"MIX_ENV", nil}
    ]

    System.cmd("git", @author ++ ["commit", "-q", "-m", "Change the fixture"],
      cd: project,
      env: env,
      stderr_to_stdout: true
    )
  end

  defp mix_calls(%{calls: calls}) do
    case File.read(calls) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  @tag subject: "verification/FR-1101/S1"
  test "a fully staged unformatted file is formatted in the commit", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, "lib/a.ex", @unformatted)
    git!(fx.project, ["add", "lib/a.ex"])

    assert {_, 0} = commit(fx)

    committed = git!(fx.project, ["show", "HEAD:lib/a.ex"])

    assert committed ==
             Code.format_string!(@unformatted) |> IO.iodata_to_binary() |> Kernel.<>("\n")

    assert git!(fx.project, ["status", "--porcelain"]) == ""
    assert mix_calls(fx) == ["format --no-compile lib/a.ex"]
  end

  @tag subject: "verification/FR-1101/S2"
  test "a staged file with unstaged edits is refused and left as it was", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, "lib/b.ex", @unformatted)
    git!(fx.project, ["add", "lib/b.ex"])
    edited = @unformatted <> "# more\n"
    put!(fx.project, "lib/b.ex", edited)

    assert {out, 1} = commit(fx)

    assert git!(fx.project, ["show", ":lib/b.ex"]) == @unformatted
    assert File.read!(Path.join(fx.project, "lib/b.ex")) == edited
    assert out =~ "mix format lib/b.ex"
    assert out =~ "git add lib/b.ex"
    assert git!(fx.project, ["rev-list", "--count", "HEAD"]) == "1\n"
  end

  # A formatter plugin makes `mix format` load paths, which compiles each
  # path dependency first; the plugin itself is defined in `.formatter.exs`,
  # so it loads without a build.
  defp with_plugin_and_path_dep(project, plugin_source) do
    put!(project, "mix.exs", """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0", deps: [{:dep, path: "dep"}]]
    end
    """)

    put!(project, "dep/mix.exs", """
    defmodule Dep.MixProject do
      use Mix.Project
      def project, do: [app: :dep, version: "0.1.0"]
    end
    """)

    put!(project, "dep/lib/dep.ex", "defmodule Dep do\nend\n")

    put!(
      project,
      ".formatter.exs",
      plugin_source <> ~s([plugins: [Fixture.Plugin], inputs: ["*.exs", "lib/**/*.ex"]]\n)
    )

    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", "Plugin"])
  end

  @plugin """
  defmodule Fixture.Plugin do
    @behaviour Mix.Tasks.Format
    def features(_opts), do: [extensions: [".fx"]]
    def format(contents, _opts), do: contents
  end

  """

  test "with no dev build the hook formats a staged file and compiles nothing", %{tmp_dir: root} do
    fx = fixture(root)
    with_plugin_and_path_dep(fx.project, @plugin)
    put!(fx.project, "lib/a.ex", @unformatted)
    git!(fx.project, ["add", "lib/a.ex"])

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:lib/a.ex"]) ==
             Code.format_string!(@unformatted) |> IO.iodata_to_binary() |> Kernel.<>("\n")

    refute File.exists?(Path.join(fx.project, "_build")), "the hook compiled:\n#{out}"
    refute Enum.any?(mix_calls(fx), &(&1 =~ ~r/^compile\b/))
  end

  test "a file the hook cannot format without a compile is committed as it is and named",
       %{tmp_dir: root} do
    fx = fixture(root)
    with_plugin_and_path_dep(fx.project, "")
    put!(fx.project, "lib/a.ex", @unformatted)
    git!(fx.project, ["add", "lib/a.ex"])

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:lib/a.ex"]) == @unformatted
    assert out =~ "lib/a.ex"
    assert out =~ "Fixture.Plugin"
    refute File.exists?(Path.join(fx.project, "_build")), "the hook compiled:\n#{out}"
  end

  test "with no dev build the hook checks a partly staged file and compiles nothing",
       %{tmp_dir: root} do
    fx = fixture(root)
    with_plugin_and_path_dep(fx.project, @plugin)
    formatted = Code.format_string!(@unformatted) |> IO.iodata_to_binary() |> Kernel.<>("\n")
    put!(fx.project, "lib/b.ex", formatted)
    git!(fx.project, ["add", "lib/b.ex"])
    edited = formatted <> "# more\n"
    put!(fx.project, "lib/b.ex", edited)

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:lib/b.ex"]) == formatted
    assert File.read!(Path.join(fx.project, "lib/b.ex")) == edited
    refute File.exists?(Path.join(fx.project, "_build")), "the hook compiled:\n#{out}"
  end

  @tag subject: "verification/FR-1101/S3"
  test "with no Elixir file staged the commit starts no mix", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, "README.md", "# Fixture\n\nMore.\n")
    git!(fx.project, ["add", "README.md"])

    assert {_, 0} = commit(fx)

    assert git!(fx.project, ["rev-list", "--count", "HEAD"]) == "2\n"
    assert mix_calls(fx) == []
  end

  @contract "openspec/changes/c/contract/a_test.exs"
  @formatted Code.format_string!(@unformatted) |> IO.iodata_to_binary() |> Kernel.<>("\n")

  # The S2 fixture: the root formatter also names `priv/*/migrations`, whose
  # own `.formatter.exs` lists `*.exs`.
  defp with_migrations(project) do
    put!(
      project,
      ".formatter.exs",
      ~s([inputs: ["*.exs", "lib/**/*.ex"], subdirectories: ["priv/*/migrations"]]\n)
    )

    put!(project, "priv/repo/migrations/.formatter.exs", ~s([inputs: ["*.exs"]]\n))
    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", "Migrations"])
  end

  @tag subject: "verification/FR-1290/S1"
  test "a staged file outside the inputs is left unchanged", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, @contract, @unformatted)
    git!(fx.project, ["add", @contract])

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:" <> @contract]) == @unformatted
    refute out =~ @contract
    assert mix_calls(fx) == []
  end

  @tag subject: "verification/FR-1290/S2"
  test "an input file is still formatted", %{tmp_dir: root} do
    fx = fixture(root)
    with_migrations(fx.project)

    for path <- ["lib/a.ex", "priv/repo/migrations/1_a.exs", @contract] do
      put!(fx.project, path, @unformatted)
    end

    git!(fx.project, ["add", "-A"])

    assert {_, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:lib/a.ex"]) == @formatted
    assert git!(fx.project, ["show", "HEAD:priv/repo/migrations/1_a.exs"]) == @formatted
    assert git!(fx.project, ["show", "HEAD:" <> @contract]) == @unformatted
    assert mix_calls(fx) == ["format --no-compile lib/a.ex priv/repo/migrations/1_a.exs"]
  end

  @tag subject: "verification/FR-1290/S3"
  test "a merge commit keeps a merged file outside the inputs", %{tmp_dir: root} do
    fx = fixture(root)
    git!(fx.project, ["checkout", "-q", "-b", "side"])
    put!(fx.project, @contract, @unformatted)
    git!(fx.project, ["add", @contract])
    git!(fx.project, @author ++ ["commit", "-q", "--no-verify", "-m", "Side"])
    git!(fx.project, ["checkout", "-q", "main"])
    put!(fx.project, "README.md", "# Fixture\n\nMain.\n")
    git!(fx.project, ["add", "README.md"])
    git!(fx.project, @author ++ ["commit", "-q", "--no-verify", "-m", "Main"])
    git!(fx.project, @author ++ ["merge", "-q", "--no-ff", "--no-commit", "side"])

    assert {_, 0} = commit(fx)

    assert git!(fx.project, ["rev-list", "--parents", "-n", "1", "HEAD"])
           |> String.split()
           |> length() == 3

    assert git!(fx.project, ["show", "HEAD:" <> @contract]) ==
             git!(fx.project, ["show", "side:" <> @contract])
  end

  @tag subject: "verification/FR-1290/S4"
  test "a partly staged file outside the inputs is not refused", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, @contract, @unformatted)
    git!(fx.project, ["add", @contract])
    edited = @unformatted <> "# more\n"
    put!(fx.project, @contract, edited)

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:" <> @contract]) == @unformatted
    assert File.read!(Path.join(fx.project, @contract)) == edited
    refute out =~ "mix format"
  end

  # Design D5: a formatter file that cannot be evaluated refuses the commit
  # as a failed `mix format` does, rather than formatting every staged file.
  test "a formatter file that cannot be read refuses the commit", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, ".formatter.exs", ~s(raise "broken formatter"\n))
    git!(fx.project, ["add", "-A"])
    git!(fx.project, @author ++ ["commit", "-q", "--no-verify", "-m", "Broken"])
    put!(fx.project, "lib/a.ex", @unformatted)
    git!(fx.project, ["add", "lib/a.ex"])

    assert {out, 1} = commit(fx)

    assert out =~ "broken formatter"
    assert out =~ "fix:"
    assert git!(fx.project, ["show", ":lib/a.ex"]) == @unformatted
    assert mix_calls(fx) == []
  end

  # Design D1: the helper's members are the files `mix format` with no file
  # argument changes when every Elixir file of the tree is unformatted.
  @tag subject: "verification/FR-1290/S2"
  test "the helper's members are what mix format with no argument formats",
       %{tmp_dir: root} do
    dir = Path.join(root, "cross")

    unformatted = %{
      "mix.exs" =>
        "defmodule Cross.MixProject do\nuse Mix.Project\ndef project, do: [app: :cross,   version: \"0.1.0\"]\nend\n",
      ".formatter.exs" =>
        ~s([inputs:   ["*.exs", "lib/**/*.ex"], subdirectories: ["priv/*/migrations"]]\n),
      "priv/repo/migrations/.formatter.exs" => ~s([inputs:   ["*.exs"]]\n),
      "lib/a.ex" => @unformatted,
      "lib/nested/c.ex" => @unformatted,
      "lib/.hidden/b.ex" => @unformatted,
      "priv/repo/migrations/1_a.exs" => @unformatted,
      "priv/repo/seeds.exs" => @unformatted,
      "test/x_test.exs" => @unformatted,
      @contract => @unformatted
    }

    for {path, text} <- unformatted, do: put!(dir, path, text)

    list = Path.join(root, "paths")
    File.write!(list, Enum.map_join(Map.keys(unformatted), &(&1 <> "\n")))

    {members, 0} =
      System.cmd("sh", ["-c", ~s(elixir "$0" < "$1"), helper(), list], cd: dir)

    {_, 0} =
      System.cmd("mix", ["format"],
        cd: dir,
        env: [{"MIX_DEPS_PATH", nil}, {"MIX_BUILD_PATH", nil}, {"MIX_ENV", nil}],
        stderr_to_stdout: true
      )

    changed =
      for {path, text} <- unformatted,
          File.read!(Path.join(dir, path)) != text,
          do: path

    assert Enum.sort(String.split(members, "\n", trim: true)) == Enum.sort(changed)
    assert "lib/.hidden/b.ex" in changed
    refute @contract in changed
  end

  @tag subject: "testing/FR-1344/S1"
  test "an actor commit runs its gate in the preferred env, not the caller MIX_ENV",
       %{tmp_dir: root} do
    fx = fixture(root)
    git!(fx.project, ["switch", "-q", "-c", "lane/env"])
    put!(fx.project, ".gatehouse.exs", "[]\n")
    git!(fx.project, ["add", ".gatehouse.exs"])

    put!(
      fx.bin,
      "mix",
      """
      #!/bin/sh
      echo "env=${MIX_ENV:-unset} $*" >> '#{fx.calls}'
      if [ "$1" = gatehouse.run ]; then
        dir="$(git rev-parse --path-format=absolute --git-common-dir)/gatehouse"
        mkdir -p "$dir"
        printf '{"gate":"precommit","tree":"%s","status":"ok"}\\n' "$4" >> "$dir/verdicts.jsonl"
      fi
      """
    )

    env = [
      {"PATH", fx.bin <> ":" <> System.get_env("PATH")},
      {"GATEHOUSE_ACTOR", "orchestrator"},
      {"GATEHOUSE_IN_HOOK", nil},
      {"MIX_ENV", "dev"}
    ]

    assert {_, 0} =
             System.cmd("git", @author ++ ["commit", "-q", "-m", "Add the gate settings"],
               cd: fx.project,
               env: env,
               stderr_to_stdout: true
             )

    assert "env=unset gatehouse.run precommit --tree " <> _ =
             Enum.find(mix_calls(fx), &(&1 =~ "gatehouse.run"))
  end

  defp helper, do: Path.join(Gatehouse.Githooks.dir(), "format-inputs.exs")
end
