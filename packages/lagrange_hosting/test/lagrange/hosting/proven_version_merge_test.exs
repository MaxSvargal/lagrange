defmodule Lagrange.Hosting.ProvenVersionMergeTest do
  @moduledoc """
  `sandbox/FR-346`: a proof that passes over a resolved merge records its
  version.

  ## Fault injection

  - mutant: `checkpoint/1` drops its `{:merge_in_progress, _}` clause -> red on S1.
  - mutant: `conclude/2` skips the marker check -> red on S2.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.ProvenVersion
  alias Lagrange.Storage.Filesystem

  setup do
    {:ok, root} =
      Filesystem.workspace_path(%{
        tenant_ref: Ash.UUID.generate(),
        environment_ref: Ash.UUID.generate()
      })

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)
    %{root: root}
  end

  @tag scenario: "sandbox/FR-346/S1"
  test "a passed proof over a resolved merge concludes it and records the version", %{
    root: root
  } do
    conflicted!(root)
    File.write!(Path.join(root, "page.txt"), "resolved\n")
    environment = environment()

    assert {:passed, %{}} = ProvenVersion.recorded({:passed, %{}}, environment.id, root)

    refute File.exists?(Path.join(root, ".git/MERGE_HEAD")), "the merge is still in progress"
    head = git(root, ["rev-parse", "HEAD"])

    assert git(root, ["rev-list", "--parents", "-n", "1", "HEAD"]) |> String.split() |> length() ==
             3

    proven = Ash.get!(Environment, environment.id, authorize?: false)
    assert proven.proven_commit_sha == head
    assert proven.proven_tree_sha == git(root, ["rev-parse", "HEAD^{tree}"])
  end

  @tag scenario: "sandbox/FR-346/S2"
  test "a merge whose file still holds a marker is left in progress and records nothing", %{
    root: root
  } do
    conflicted!(root)
    environment = environment()

    assert {:passed, %{}} = ProvenVersion.recorded({:passed, %{}}, environment.id, root)

    assert File.exists?(Path.join(root, ".git/MERGE_HEAD"))
    assert Ash.get!(Environment, environment.id, authorize?: false).proven_commit_sha == nil
  end

  defp conflicted!(root) do
    git(root, ["init", "-q", "-b", "main"])
    File.write!(Path.join(root, "page.txt"), "base\n")
    commit!(root, "base")
    git(root, ["checkout", "-q", "-b", "side"])
    File.write!(Path.join(root, "page.txt"), "side\n")
    commit!(root, "side")
    git(root, ["checkout", "-q", "main"])
    File.write!(Path.join(root, "page.txt"), "main\n")
    commit!(root, "main")
    {_out, 1} = System.cmd("git", ["-C", root, "merge", "-q", "side"], stderr_to_stdout: true)
    assert File.read!(Path.join(root, "page.txt")) =~ "<<<<<<<"
  end

  defp commit!(root, message) do
    git(root, ["add", "-A"])

    git(root, [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.com",
      "commit",
      "-q",
      "-m",
      message
    ])
  end

  defp git(root, args) do
    {out, 0} = System.cmd("git", ["-C", root | args], stderr_to_stdout: true)
    String.trim(out)
  end

  defp environment do
    project =
      Ash.create!(Project, %{owner_ref: Ash.UUID.generate(), name: "merged"},
        action: :create,
        authorize?: false
      )

    Ash.create!(
      Environment,
      %{
        project_id: project.id,
        name: "preview",
        target_stack: :elixir,
        template_name: "elixir",
        purpose: :development
      },
      action: :create,
      authorize?: false
    )
  end
end
