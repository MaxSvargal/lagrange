# protects: a project's install writes its config, aliases, attributes, driver and hooks, keeps what a config already holds, and changes nothing on a second run (testing/FR-1002/S1 to S2, verification/FR-998/S1)
Code.require_file("../../support/install_fixture.exs", __DIR__)

defmodule Mix.Tasks.Gatehouse.InstallProjectTest do
  # Sync: node_global -- Igniter's test projects run tasks in this node.
  use ExUnit.Case, async: false
  # guards: Mix.Tasks.Gatehouse.Install

  import Igniter.Test
  import Gatehouse.InstallFixture

  test "a project gets its config, aliases, attributes and driver" do
    igniter = install()

    assert_creates(igniter, ".gatehouse.exs")

    assert_creates(
      igniter,
      ".gitattributes",
      "derived.lock merge=bookkeeping\naccess.matrix merge=bookkeeping\ntest.ceiling merge=bookkeeping\ntime.ceiling merge=bookkeeping\ncomplexity.ceiling merge=bookkeeping\nhand_lines.ceiling merge=bookkeeping\nunchecked_rules.ceiling merge=bookkeeping\n*.ceiling merge=bookkeeping\n"
    )

    assert_has_task(igniter, "gatehouse.merge_driver", [])

    mix = source(igniter, "mix.exs")
    assert mix =~ ~s(precommit: ["gatehouse.run precommit"])
    assert mix =~ ~s(prepush: ["gatehouse.run prepush"])
    assert mix =~ ~s(fix: ["gatehouse.fix"])
    assert mix =~ "gatehouse.merge_driver"
    assert mix =~ "precommit: :test"
    assert mix =~ "prepush: :test"
  end

  test "a new project's config holds itself read-only and runs the read-only step" do
    {config, _} = Code.eval_string(source(install(), ".gatehouse.exs"))
    assert config[:readonly] == [".gatehouse.exs"]
    assert :readonly in config[:gates][:precommit]
  end

  @tag scenario: "verification/FR-998/S1"
  test "a new product gets a graph section and a graph step on precommit" do
    igniter = install(test_project(app_name: :shop))

    {config, _} = Code.eval_string(source(igniter, ".gatehouse.exs"))
    assert config[:graph] == [root: "lib/shop", namespace: Shop]
    assert :graph in config[:gates][:precommit]
  end

  describe "testing/FR-1002" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    @tag scenario: "testing/FR-1002/S1"
    test "testing/FR-1002/S1 a fresh install points the hooks and adds them to setup", ctx do
      igniter = install()

      assert_has_task(igniter, "gatehouse.githooks", [])
      assert source(igniter, "mix.exs") =~ ~r/setup: \[[^\]]*"gatehouse.githooks"/

      top = checkout(ctx.tmp_dir)
      run_scheduled(igniter, "gatehouse.githooks", top)

      assert Path.expand(git_config(top, "core.hooksPath"), top) == Gatehouse.Githooks.dir()
    end

    @tag scenario: "testing/FR-1002/S2"
    test "testing/FR-1002/S2 a product's own hooks stay", ctx do
      top = checkout(ctx.tmp_dir)
      File.mkdir_p!(Path.join(top, ".githooks"))
      git(top, ["config", "core.hooksPath", ".githooks"])

      run_scheduled(install(), "gatehouse.githooks", top)

      assert git_config(top, "core.hooksPath") == ".githooks"
    end
  end

  test "an existing precommit alias is replaced" do
    project =
      test_project(
        files: %{
          "mix.exs" => """
          defmodule Test.MixProject do
            use Mix.Project

            def project, do: [app: :test, version: "0.1.0", aliases: aliases()]
            def cli, do: [preferred_envs: [precommit: :dev]]

            defp aliases, do: [precommit: ["format", "test"]]
          end
          """
        }
      )

    mix = project |> install() |> source("mix.exs")

    assert mix =~ ~s(precommit: ["gatehouse.run precommit"])
    refute mix =~ ~s("format", "test")
    assert mix =~ "precommit: :test"
  end

  test "a config already there keeps its globs and gets their lines" do
    config = ~s([bookkeeping: [kinds: [baseline: ["ops/baselines/*.tsv"]]]]\n)

    igniter =
      install(
        test_project(files: %{".gatehouse.exs" => config, ".gitattributes" => "*.png binary\n"})
      )

    assert_unchanged(igniter, ".gatehouse.exs")

    assert source(igniter, ".gitattributes") ==
             "*.png binary\nops/baselines/*.tsv merge=bookkeeping\n"
  end

  test "a second install changes nothing" do
    install()
    |> apply_igniter!()
    |> install()
    |> assert_unchanged()
  end

  defp checkout(dir) do
    git(dir, ["init", "-b", "main", "-q"])
    File.write!(Path.join(dir, ".gatehouse.exs"), "[]\n")
    dir
  end

  defp run_scheduled(igniter, task, dir) do
    assert {^task, args} = List.keyfind(igniter.tasks, task, 0)
    File.cd!(dir, fn -> Mix.Task.rerun(task, args) end)
  end

  defp git_config(dir, key) do
    {value, 0} = System.cmd("git", ["config", key], cd: dir)
    String.trim(value)
  end
end
