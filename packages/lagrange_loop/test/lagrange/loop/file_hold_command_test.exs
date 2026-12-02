# protects: coding-loop/FR-429 hold and unhold write the key, and the person lifts the person's hold
defmodule Lagrange.Loop.FileHoldCommandTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.FileHold

  @path "openspec/changes/c/.openspec.yaml"

  defp meta_at(root, ref) do
    {:ok, meta} = Metadata.parse(git!(root, ["show", "#{ref}:#{@path}"]) <> "\n")
    meta
  end

  defp head(root), do: git!(root, ["rev-parse", "HEAD"])

  @tag scenario: "coding-loop/FR-429/S1"
  test "coding-loop/FR-429/S1 the orchestrator holds and lifts its own hold", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    before = head(root)

    assert {:ok, held} =
             FileHold.hold(root, "c", "worked in a lane", by: :orchestrator, actor: :person)

    assert git!(root, ["diff", "--name-only", before, held]) == @path
    assert Metadata.text(meta_at(root, held), "hold") == "worked in a lane"
    assert Metadata.text(meta_at(root, held), "hold_by") == "orchestrator"
    assert git!(root, ["log", "-1", "--format=%B"]) =~ "Hold-Set-By: orchestrator"

    assert {:ok, lifted} = FileHold.unhold(root, "c", by: :orchestrator, actor: :person)
    assert git!(root, ["diff", "--name-only", held, lifted]) == @path
    assert Metadata.text(meta_at(root, lifted), "hold") == nil
    assert Metadata.text(meta_at(root, lifted), "hold_by") == nil
    assert git!(root, ["log", "-1", "--format=%B"]) =~ "Hold-Lifted-By: orchestrator"

    assert git!(root, ["show", "#{lifted}:#{@path}"]) ==
             git!(root, ["show", "#{before}:#{@path}"])
  end

  @tag scenario: "coding-loop/FR-429/S2"
  test "coding-loop/FR-429/S2 the orchestrator cannot lift the person's hold", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\nhold: owner review\n")})
    before = head(root)
    text = File.read!(Path.join(root, @path))

    # A local edit naming the orchestrator does not count: the base decides.
    File.write!(Path.join(root, @path), text <> "hold_by: orchestrator\n")

    assert {:error, reason} = FileHold.unhold(root, "c", by: :orchestrator, actor: :person)
    assert reason =~ "the person"
    assert head(root) == before
    assert File.read!(Path.join(root, @path)) == text <> "hold_by: orchestrator\n"

    File.write!(Path.join(root, @path), text)
    assert {:ok, lifted} = FileHold.unhold(root, "c", actor: :person)
    assert Metadata.text(meta_at(root, lifted), "hold") == nil
    assert git!(root, ["log", "-1", "--format=%B"]) =~ "Hold-Lifted-By: person"
  end

  @tag scenario: "coding-loop/FR-429/S3"
  @tag env: %{"GATEHOUSE_ACTOR" => "agent"}
  test "coding-loop/FR-429/S3 an agent is refused", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    before = head(root)

    error =
      assert_raise Mix.Error, fn ->
        ExUnit.CaptureIO.capture_io(fn ->
          Mix.Tasks.Lagrange.Loop.command(["hold", "c", "--reason", "x"], root: root)
        end)
      end

    assert error.message =~ "GATEHOUSE_ACTOR is agent"
    assert head(root) == before
    assert git!(root, ["status", "--porcelain"]) == ""
  end
end
