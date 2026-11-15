defmodule Gatehouse.GateAliasTest do
  # Sync: node_cwd -- the gatehouse tasks find the root from the working directory
  use ExUnit.Case, async: false

  # protects: testing/FR-1226, the refusal names an alias that records no pass; testing/FR-1227, a wrapped alias records its pass only when green; testing/FR-1228, hook setup warns about an unwrapped gate alias

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Gatehouse.Gates
  alias Gatehouse.GitFixture

  @gate_alias Path.expand("../../priv/mix/gate_alias.exs", __DIR__)

  defp mix_exs(name, aliases) do
    """
    defmodule #{name}.MixProject do
      use Mix.Project

      def project do
        [app: :scratch, version: "0.1.0", aliases: aliases()]
      end

      defp aliases do
        [
          setup: ["deps.get"],
          "ecto.reset": ["ecto.drop"],
          #{aliases}
        ]
      end
    end
    """
  end

  defp repo!(dir, mix_exs) do
    GitFixture.repo!(dir, %{
      ".gitignore" => "_build/\n",
      ".gatehouse.exs" => "[]\n",
      "mix.exs" => mix_exs
    })
  end

  defp refusal(dir) do
    assert catch_exit(
             File.cd!(dir, fn -> Mix.Tasks.Gatehouse.Passed.run(["prepush", "HEAD"]) end)
           ) == {:shutdown, 1}

    assert_received {:mix_shell, :error, [message]}
    message
  end

  @tag scenario: "testing/FR-1226/S1"
  test "an unwrapped alias is named by its mix.exs line and the step to append", %{
    tmp_dir: dir
  } do
    source = mix_exs("UnwrappedAlias", ~s(prepush: ["test", "format --check-formatted"]))
    assert source |> String.split("\n") |> Enum.at(11) =~ "prepush:"
    repo!(dir, source)

    message = refusal(dir)
    assert message =~ "mix.exs:12"
    assert message =~ "gatehouse.passed.record prepush"
    assert message =~ "records no pass"
  end

  @tag scenario: "testing/FR-1226/S2"
  test "no alias keeps the message of testing/FR-940", %{tmp_dir: dir} do
    repo!(dir, mix_exs("NoAlias", ~s(precommit: ["test"])))

    message = refusal(dir)
    assert message =~ "prepush has no recorded pass on HEAD; run `mix prepush`"
    refute message =~ "alias"
  end

  @tag subject: "Gatehouse.AliasFinding/recorded-alias"
  test "an alias ending with the record step, or running the gate, is not named", %{
    tmp_dir: dir
  } do
    for steps <- [
          ~s(["test", "gatehouse.passed.record prepush"]),
          ~s(["compile", "gatehouse.run prepush --all"]),
          ~s(["test", &IO.inspect/1])
        ] do
      File.write!(Path.join(dir, "mix.exs"), mix_exs("Recorded", "prepush: #{steps}"))
      assert Gatehouse.AliasFinding.finding(:prepush, dir) == nil, steps
    end
  end

  @tag subject: "Gatehouse.AliasFinding/alias-line"
  test "the line is the one the alias key starts on, past other keys that name the gate", %{
    tmp_dir: dir
  } do
    source = """
    defmodule AliasLine.MixProject do
      use Mix.Project

      def cli, do: [preferred_envs: [prepush: :test]]

      def project, do: [app: :scratch, aliases: aliases()]

      defp aliases do
        [
          prepush:
            [
              "test"
            ]
        ]
      end
    end
    """

    File.write!(Path.join(dir, "mix.exs"), source)
    assert Gatehouse.AliasFinding.finding(:prepush, dir) =~ "mix.exs:10 "
  end

  defp wrapped!(dir, name, steps) do
    repo!(dir, """
    Code.require_file(#{inspect(@gate_alias)})

    defmodule #{name}.MixProject do
      use Mix.Project

      def project do
        [app: :#{Macro.underscore(name)}, version: "0.1.0", aliases: [prepush: Gatehouse.GateAlias.wrap(:prepush, #{steps})]]
      end
    end
    """)
  end

  # Mix caches a loaded project by its app, so each scratch project has an app of its own.
  defp in_scratch(dir, app, fun), do: Mix.Project.in_project(app, dir, fn _ -> fun.() end)

  @tag scenario: "testing/FR-1227/S1"
  test "a green wrapped run records its pass, and the hook's read finds it", %{tmp_dir: dir} do
    wrapped!(dir, "WrapGreen", ~s(["help"]))

    in_scratch(dir, :wrap_green, fn ->
      Mix.Task.run("prepush")
      assert_received {:mix_shell, :info, ["prepush: pass recorded"]}

      Mix.Tasks.Gatehouse.Passed.run(["prepush", "HEAD"])
      assert_received {:mix_shell, :info, ["prepush: passed on HEAD"]}
    end)

    assert Gates.passed?(:prepush, "HEAD", dir)
  end

  @tag scenario: "testing/FR-1227/S2"
  test "a red step stops the wrapped alias before it records", %{tmp_dir: dir} do
    wrapped!(dir, "WrapRed", ~s(["cmd false", "cmd true"]))

    assert in_scratch(dir, :wrap_red, fn -> catch_exit(Mix.Task.run("prepush")) end) == 1
    refute File.exists?(Gates.ledger(:prepush, dir))
  end

  @tag subject: "Gatehouse.GateAlias/dirty-tree"
  test "a wrapped run on a dirty tree says its steps passed and nothing was recorded", %{
    tmp_dir: dir
  } do
    wrapped!(dir, "WrapDirty", ~s(["cmd true"]))
    File.write!(Path.join(dir, "mix.exs"), "# changed\n", [:append])

    assert in_scratch(dir, :wrap_dirty, fn -> catch_exit(Mix.Task.run("prepush")) end) ==
             {:shutdown, 1}

    assert_received {:mix_shell, :error,
                     ["prepush: the steps passed but no pass was recorded" <> _]}

    refute File.exists?(Gates.ledger(:prepush, dir))
  end

  @tag subject: "Gatehouse.GateAlias/wrap"
  test "wrap appends the record step after every step, and keeps function steps", %{
    tmp_dir: dir
  } do
    wrapped!(dir, "WrapSteps", ~s(["a", &IO.inspect/1]))

    assert in_scratch(dir, :wrap_steps, fn -> Mix.Project.config()[:aliases][:prepush] end) ==
             ["a", &IO.inspect/1, "gatehouse.passed.record prepush"]
  end

  defp githooks(dir) do
    assert File.cd!(dir, fn -> Mix.Tasks.Gatehouse.Githooks.run([]) end) == :ok
    assert_received {:mix_shell, :info, ["git core.hooksPath -> " <> _]}
  end

  @tag scenario: "testing/FR-1228/S1"
  test "setup names an unwrapped alias by its line and the step to append, and succeeds", %{
    tmp_dir: dir
  } do
    repo!(dir, mix_exs("SetupUnwrapped", ~s(prepush: ["test"])))

    githooks(dir)
    assert_received {:mix_shell, :error, ["warning: " <> warning]}
    assert warning =~ "mix.exs:12"
    assert warning =~ "gatehouse.passed.record prepush"
  end

  @tag subject: "Gatehouse.AliasFinding/setup-quiet"
  test "setup is quiet about wrapped gate aliases", %{tmp_dir: dir} do
    repo!(
      dir,
      mix_exs(
        "SetupWrapped",
        ~s(prepush: ["test", "gatehouse.passed.record prepush"], precommit: ["gatehouse.run precommit"])
      )
    )

    githooks(dir)
    refute_received {:mix_shell, :error, _}
  end
end
