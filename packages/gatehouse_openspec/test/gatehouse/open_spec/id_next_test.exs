defmodule Gatehouse.OpenSpec.IdNextTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.IdNext

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "openspec/changes"))
    git_init(root)
    :ok
  end

  defp spec(root, capability, body) do
    put(root, "openspec/specs/#{capability}/spec.md", body)
    git(root, ~w(add -A))
  end

  defp next(root, capability), do: IdNext.next(capability, 1, root)

  test "a namespace held only by a sibling's headings still mints", %{tmp_dir: root} do
    spec(
      root,
      "fixture-studio-canvas",
      "### Requirement: `fixture-studio/FR-012` Pan the canvas\n"
    )

    assert next(root, "fixture-studio") == {:ok, ["fixture-studio/FR-013"]}
  end

  test "allocation runs from the highest id across every sibling", %{tmp_dir: root} do
    spec(
      root,
      "fixture-studio-canvas",
      "### Requirement: `fixture-studio/FR-012` Pan the canvas\n"
    )

    spec(
      root,
      "fixture-studio-shell",
      "### Requirement: `fixture-studio/FR-040` Switch projects\n"
    )

    assert IdNext.next("fixture-studio", 2, root) ==
             {:ok, ["fixture-studio/FR-041", "fixture-studio/FR-042"]}
  end

  test "a directory name is still a namespace", %{tmp_dir: root} do
    spec(root, "fixture-design", "### Requirement: `fixture-design/FR-003` Stream a frame\n")

    assert next(root, "fixture-design") == {:ok, ["fixture-design/FR-004"]}
  end

  test "a typo is refused", %{tmp_dir: root} do
    spec(
      root,
      "fixture-studio-canvas",
      "### Requirement: `fixture-studio/FR-012` Pan the canvas\n"
    )

    assert {:error, message} = next(root, "studios")
    assert message =~ "no capability `studios`"
  end

  test "an id mentioned outside a requirement heading is not a namespace", %{tmp_dir: root} do
    spec(root, "fixture-design", "See `fixture-ghost/FR-001` for background.\n")

    assert {:error, message} = next(root, "fixture-ghost")
    assert message =~ "no capability `fixture-ghost`"
  end

  test "an id mentioned in a change's prose or comment is not taken", %{tmp_dir: root} do
    spec(
      root,
      "fixture-studio-canvas",
      "### Requirement: `fixture-studio/FR-012` Pan the canvas\n"
    )

    put(root, "openspec/changes/cite-an-example/tasks.md", """
    - [ ] 1.1 Allocate an id. <!-- e.g. fixture-studio/FR-9999 -->
      A heading such as `fixture-studio/FR-9999` is what the task must ignore.
    """)

    git(root, ~w(add -A))

    assert next(root, "fixture-studio") == {:ok, ["fixture-studio/FR-013"]}
  end

  test "a namespace that prefixes another is not read from it", %{tmp_dir: root} do
    spec(root, "fixture-design", "### Requirement: `fixture-design/FR-003` Stream a frame\n")

    spec(
      root,
      "fixture-studio-fixture-design",
      "### Requirement: `fixture-studio-fixture-design/FR-050` Pick a kit\n"
    )

    assert next(root, "fixture-design") == {:ok, ["fixture-design/FR-004"]}
  end

  test "a root with no changes directory is refused", %{tmp_dir: root} do
    File.rm_rf!(Path.join(root, "openspec/changes"))

    assert {:error, message} = next(root, "fixture-design")
    assert message =~ "no openspec/changes here"
  end
end
