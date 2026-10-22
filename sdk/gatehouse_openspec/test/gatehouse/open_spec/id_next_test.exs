defmodule Gatehouse.OpenSpec.IdNextTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.IdNext

  @moduletag :tmp_dir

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
    spec(root, "studio-canvas", "### Requirement: `studio/FR-012` Pan the canvas\n")

    assert next(root, "studio") == {:ok, ["studio/FR-013"]}
  end

  test "allocation runs from the highest id across every sibling", %{tmp_dir: root} do
    spec(root, "studio-canvas", "### Requirement: `studio/FR-012` Pan the canvas\n")
    spec(root, "studio-shell", "### Requirement: `studio/FR-040` Switch projects\n")

    assert IdNext.next("studio", 2, root) == {:ok, ["studio/FR-041", "studio/FR-042"]}
  end

  test "a directory name is still a namespace", %{tmp_dir: root} do
    spec(root, "design", "### Requirement: `design/FR-003` Stream a frame\n")

    assert next(root, "design") == {:ok, ["design/FR-004"]}
  end

  test "a typo is refused", %{tmp_dir: root} do
    spec(root, "studio-canvas", "### Requirement: `studio/FR-012` Pan the canvas\n")

    assert {:error, message} = next(root, "studios")
    assert message =~ "no capability `studios`"
  end

  test "an id mentioned outside a requirement heading is not a namespace", %{tmp_dir: root} do
    spec(root, "design", "See `ghost/FR-001` for background.\n")

    assert {:error, message} = next(root, "ghost")
    assert message =~ "no capability `ghost`"
  end

  test "an id mentioned in a change's prose or comment is not taken", %{tmp_dir: root} do
    spec(root, "studio-canvas", "### Requirement: `studio/FR-012` Pan the canvas\n")

    put(root, "openspec/changes/cite-an-example/tasks.md", """
    - [ ] 1.1 Allocate an id. <!-- e.g. studio/FR-9999 -->
      A heading such as `studio/FR-9999` is what the task must ignore.
    """)

    git(root, ~w(add -A))

    assert next(root, "studio") == {:ok, ["studio/FR-013"]}
  end

  test "a namespace that prefixes another is not read from it", %{tmp_dir: root} do
    spec(root, "design", "### Requirement: `design/FR-003` Stream a frame\n")
    spec(root, "studio-design", "### Requirement: `studio-design/FR-050` Pick a kit\n")

    assert next(root, "design") == {:ok, ["design/FR-004"]}
  end

  test "a root with no changes directory is refused", %{tmp_dir: root} do
    File.rm_rf!(Path.join(root, "openspec/changes"))

    assert {:error, message} = next(root, "design")
    assert message =~ "no openspec/changes here"
  end
end
