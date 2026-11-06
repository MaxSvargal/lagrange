defmodule Gatehouse.OpenSpec.MixTasksTest do
  # Sync: app_env, node_global -- it sets the :gatehouse root env and the node's Mix.shell.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    Application.put_env(:gatehouse, :root, root)
    Mix.shell(Mix.Shell.IO)
    on_exit(fn -> Application.delete_env(:gatehouse, :root) end)

    config(root, [])

    put(root, "openspec/specs/fixture-shop/spec.md", """
    ## Requirements

    ### Requirement: `fixture-shop/FR-001` — a basket holds items

    The basket SHALL hold items.
    """)

    change(root, "basket", %{
      ".openspec.yaml" => "status: proposed\n",
      "tasks.md" => "## 1. A\n\n- [x] 1.1 Do it.\n"
    })

    git_init(root)
    commit(root, "fixture")
    :ok
  end

  defp mix(task, args) do
    Mix.Task.reenable(task)
    capture_io(fn -> Mix.Task.run(task, args) end)
  end

  test "ids lists none on a clean tree" do
    assert mix("gatehouse.openspec.ids", ["--list"]) =~ "id collisions: 0"
  end

  test "status names the offender, and --fix renames it", %{tmp_dir: root} do
    assert_raise Mix.Error, ~r/basket.*not a state/s, fn ->
      mix("gatehouse.openspec.status", [])
    end

    assert mix("gatehouse.openspec.status", ["--fix"]) =~ "1 changes, all stated"

    assert File.read!(Path.join(root, "openspec/changes/basket/.openspec.yaml")) =~
             "status: in-progress\n"
  end

  @tag scenario: "verification/FR-1011/S3"
  test "roadmap prints text, JSON and markdown and writes no file", %{tmp_dir: root} do
    assert mix("gatehouse.openspec.roadmap", []) =~ "wave 0\n  basket  proposed, startable"

    assert %{"changes" => [%{"id" => "basket"}]} =
             JSON.decode!(mix("gatehouse.openspec.roadmap", ["--json"]))

    assert mix("gatehouse.openspec.roadmap", ["--markdown"]) =~ "| 0 | [basket]"
    assert {"", 0} = System.cmd("git", ["status", "--porcelain"], cd: root)
  end

  test "id_next prints the next free ids" do
    assert mix("gatehouse.openspec.id_next", ["fixture-shop", "--count", "2"]) ==
             "fixture-shop/FR-002\nfixture-shop/FR-003\n"

    assert_raise Mix.Error, ~r/usage/, fn -> mix("gatehouse.openspec.id_next", []) end
  end
end
