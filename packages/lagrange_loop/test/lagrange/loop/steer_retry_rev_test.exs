defmodule Lagrange.Loop.SteerRetryRevTest do
  # protects: coding-loop/FR-800 a priority command carrying the rev that
  # status, or its own refusal, named applies, even after the base moved
  # or a publish was refused.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Steer
  alias Lagrange.Loop.Store.Subject

  defp fixture(dir) do
    root =
      repo!(dir, %{
        "a" => planned(),
        "b" => planned("status: approved\npriority: 1\n"),
        "c" => planned(),
        "d" => planned()
      })

    File.cd!(root, fn -> File.cwd!() end)
  end

  defp subject!(root, rev, value) do
    Ash.Seed.seed!(Subject, %{
      repo_root: root,
      subject: "priority",
      value: value,
      rev: rev,
      person: "bo",
      updated_at: DateTime.utc_now()
    })
  end

  defp status!(root) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["status"]) end) end)
  end

  defp rev!(refusal) do
    [_, rev] = Regex.run(~r/--rev (\d+)/, refusal)
    String.to_integer(rev)
  end

  defp origin!(dir, root) do
    origin = Path.join(dir, "origin.git")
    git!(dir, ["clone", "-q", "--bare", root, origin])
    git!(root, ["remote", "add", "origin", origin])
    git!(root, ["fetch", "-q", "origin"])
    git!(root, ["branch", "-q", "--set-upstream-to=origin/main", "main"])
    origin
  end

  defp refuse_pushes!(origin) do
    hook = Path.join([origin, "hooks", "pre-receive"])
    File.write!(hook, "#!/bin/sh\necho refused by the test >&2\nexit 1\n")
    File.chmod!(hook, 0o755)
  end

  # protects: status names the rev a priority command checks, not the stored one
  test "a command carrying the rev status shows applies after the base moved", %{dir: dir} do
    root = fixture(dir)
    subject!(root, 31, "a 1")

    assert status!(root) =~ "priority 32"
    assert {"priority", 32} in Steer.revs(root)

    assert {:ok, :applied, %{rev: 33, value: "b 1, c 2"}} =
             Steer.priority(root, "c", 2, rev: 32, by: :orchestrator)
  end

  # protects: two refusals in a row each name a rev that the next call applies with
  test "a retry with the rev a refusal names applies, twice in a row", %{dir: dir} do
    root = fixture(dir)
    origin = origin!(dir, root)
    subject!(root, 31, "a 1")

    assert {:error, stale} = Steer.priority(root, "c", 2, rev: 31, by: :orchestrator)
    assert stale =~ "stale"

    refuse_pushes!(origin)

    assert {:error, refused} =
             Steer.priority(root, "c", 2, rev: rev!(stale), by: :orchestrator)

    assert refused =~ "refused"
    refute git!(root, ["show", "main:openspec/changes/c/.openspec.yaml"]) =~ "priority: 2"
    assert {"priority", rev!(refused)} in Steer.revs(root)

    File.rm!(Path.join([origin, "hooks", "pre-receive"]))

    assert {:ok, :applied, %{value: "b 1, c 2"}} =
             Steer.priority(root, "c", 2, rev: rev!(refused), by: :orchestrator)

    assert git!(origin, ["show", "main:openspec/changes/c/.openspec.yaml"]) =~ "priority: 2"
  end
end
