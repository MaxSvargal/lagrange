defmodule Mix.Tasks.GatehouseOpenspec.InstallTest do
  use ExUnit.Case, async: false
  # Sync: node_global -- Igniter's test projects run tasks in this node.
  # guards: Mix.Tasks.GatehouseOpenspec.Install

  import Igniter.Test

  defp install(project), do: Igniter.compose_task(project, "gatehouse_openspec.install", [])

  defp source(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  test "without a tree it changes nothing" do
    test_project()
    |> install()
    |> assert_unchanged()
    |> assert_has_notice(&(&1 =~ "No openspec/ tree"))
  end

  test "with a tree it adds the gates, the section, the step and the aliases" do
    igniter = install(test_project(files: %{"openspec/config.yaml" => "schema: x\n"}))

    {config, _} = Code.eval_string(source(igniter, ".gatehouse.exs"))
    assert config[:extensions] == [Gatehouse.OpenSpec]
    assert config[:openspec] == [root: "openspec", trees: ["."]]
    assert {:openspec, Gatehouse.OpenSpec} in config[:gates][:prepush]
    refute {:openspec, Gatehouse.OpenSpec} in config[:gates][:precommit]

    mix = source(igniter, "mix.exs")
    assert mix =~ "gatehouse.openspec.check"
    assert mix =~ "gatehouse.openspec.schemas"
    assert mix =~ "gatehouse.merge_driver"
    assert source(igniter, ".gitignore") =~ "/openspec/schemas"
  end

  test "a second install changes nothing" do
    test_project(files: %{"openspec/config.yaml" => "schema: x\n"})
    |> install()
    |> apply_igniter!()
    |> install()
    |> assert_unchanged()
  end

  test "a config without a gates list keeps the defaults" do
    igniter =
      install(
        test_project(
          files: %{
            "openspec/config.yaml" => "schema: x\n",
            ".gatehouse.exs" => "[tests: [sources: [\"lib/**/*.ex\"]]]\n"
          }
        )
      )

    {config, _} = Code.eval_string(source(igniter, ".gatehouse.exs"))
    refute config[:gates]
    assert config[:tests] == [sources: ["lib/**/*.ex"]]
    assert config[:extensions] == [Gatehouse.OpenSpec]
  end

  test "the gate step reports each check's findings, blocking as its check does", %{} do
    root = Path.join(System.tmp_dir!(), "openspec-step-#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(root, "openspec/changes/broken"))
    File.write!(Path.join(root, ".gatehouse.exs"), "[extensions: [Gatehouse.OpenSpec]]\n")
    on_exit(fn -> File.rm_rf!(root) end)
    {_, 0} = System.cmd("git", ["init", "-q"], cd: root)

    findings = Gatehouse.OpenSpec.findings(root)

    assert Enum.any?(findings, & &1.blocking)
    assert {:failed, _} = Gatehouse.Gates.run_check(Gatehouse.OpenSpec, root)
  end
end
