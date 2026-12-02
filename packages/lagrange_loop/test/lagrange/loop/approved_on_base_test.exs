# protects: coding-loop/FR-731 the approved lists show what the base holds approved
defmodule Lagrange.Loop.ApprovedOnBaseTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Orchestrator, Status}

  # A checkout detached at `main`, which holds `c2` approved and `c1` a
  # draft, plus one local commit that approves `c1`.
  defp fixture(dir) do
    root =
      repo!(dir, %{
        "c1" => planned("status: draft\n"),
        "c2" => planned("status: approved\n")
      })

    git!(root, ["checkout", "-q", "--detach", "main"])

    write!(
      root,
      "openspec/changes/c1/.openspec.yaml",
      "schema: lagrange\nblast_radius: coupled\nstatus: approved\n"
    )

    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "approve c1"])
    {root, String.slice(git!(root, ["rev-parse", "HEAD"]), 0, 8)}
  end

  defp watch_head(root) do
    watch = Path.join([Path.dirname(root), Path.basename(root) <> ".loop", "watch"])
    if File.exists?(Path.join(watch, ".git")), do: git!(watch, ["rev-parse", "HEAD"])
  end

  @tag scenario: "coding-loop/FR-731/S1"
  test "status lists an unlanded approval apart", %{dir: dir} do
    {root, sha8} = fixture(dir)
    Lagrange.Loop.Watch.view(root, git!(root, ["rev-parse", "HEAD"]), [])
    before = watch_head(root)
    assert before

    report = Status.report(root)

    [approved | _] = String.split(report, "Approved:\n", parts: 2) |> tl()
    [rows, _] = String.split(approved, "\n\n", parts: 2)
    assert rows =~ "c2: "
    refute rows =~ ~r/^  c1:/m
    assert rows =~ "c1: approved here at #{sha8}, not on main"
    assert watch_head(root) == before
  end

  @tag scenario: "coding-loop/FR-731/S2"
  test "the digest lists the same", %{dir: dir} do
    {root, sha8} = fixture(dir)

    body = Orchestrator.brief(root, base: "main").body
    [_, section] = String.split(body, "approved:\n", parts: 2)
    lines = section |> String.split("\n") |> Enum.take_while(&String.starts_with?(&1, "  "))

    assert [c2, here] = lines
    assert c2 =~ "  c2: "
    assert here == "  c1: approved here at #{sha8}, not on main"
  end

  @tag scenario: "coding-loop/FR-731/S3"
  test "the watch does not start an unlanded approval", %{dir: dir} do
    {root, _sha8} = fixture(dir)

    started = tick(root).start

    assert ["c2"] in started
    refute Enum.any?(started, &("c1" in &1))
  end
end
