defmodule Lagrange.Loop.SharedPathLockTest do
  @moduledoc """
  A directory lock narrows to the files the change's plan names under it, a
  file of `loop: [shared_paths:]` takes no path lock, and a claim wait names
  the holder's expected end.
  """
  # guards: one shared directory or registry file no longer holds whole changes apart
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Claims, Locks, Seat}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @registry "test/support/fixtures/registry.ex"
  @po "priv/gettext/ru/LC_MESSAGES/default.po"

  defp repo!(root, shared) do
    File.write!(
      Path.join(root, ".gatehouse.exs"),
      "[extensions: [Lagrange.Loop.Config], loop: [shared_paths: #{inspect(shared)}]]\n"
    )

    for file <- [
          @registry,
          @po,
          "test/support/fixtures/orders.ex",
          "test/resher_web/live/a_test.exs"
        ] do
      File.mkdir_p!(Path.dirname(Path.join(root, file)))
      File.write!(Path.join(root, file), "x\n")
    end

    root
  end

  defp change(root, name, tasks) do
    dir = Path.join([root, "openspec", "changes", name])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "tasks.md"), "## 1. Work\n\n" <> tasks)
    name
  end

  defp conflict(root, a, b),
    do: Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}])

  @tag subject: "Lagrange.Loop.Locks.claims/2"
  test "a directory lock narrows to the files the change names under it", %{tmp_dir: root} do
    repo!(root, [])

    a =
      change(
        root,
        "a",
        "- [ ] 1.1 Add fixtures under `test/support`.\n- [ ] 1.2 Write `test/support/fixtures/orders.ex`.\n"
      )

    b = change(root, "b", "- [ ] 1.1 Edit `test/support/fixtures/other.ex`.\n")
    c = change(root, "c", "- [ ] 1.1 Edit the tests of `test/resher_web/live`.\n")
    d = change(root, "d", "- [ ] 1.1 Edit `test/resher_web/live/a_test.exs`.\n")

    assert Locks.claim(root, a) == ["path:test/support/fixtures/orders.ex"]
    assert conflict(root, a, b) == nil
    assert "path:test/resher_web/live" in Locks.claim(root, c)
    assert {_, "lane/b"} = conflict(root, c, d)
  end

  @tag subject: "Lagrange.Loop.Locks.claims/2"
  test "a shared registry file takes no path lock; another file still does", %{tmp_dir: root} do
    repo!(root, [@registry, "priv/gettext/**/*.po"])
    a = change(root, "a", "- [ ] 1.1 Register in `#{@registry}` and `#{@po}`.\n")
    b = change(root, "b", "- [ ] 1.1 Register in `#{@registry}`; translate `#{@po}`.\n")
    c = change(root, "c", "- [ ] 1.1 Edit `test/support/fixtures/orders.ex`.\n")
    d = change(root, "d", "- [ ] 1.1 Edit `test/support/fixtures/orders.ex`.\n")

    assert Locks.claim(root, a) == []
    assert conflict(root, a, b) == nil
    assert {"path:test/support/fixtures/orders.ex", "lane/b"} = conflict(root, c, d)
  end

  @tag subject: "Lagrange.Loop.Claims.wait/1"
  test "a claim wait names the holder's expected end and still parses as a claim" do
    live = [
      %{
        change: "34-x",
        holder: "lane/rs22e-1219 on gate",
        locks: ["path:test/support"],
        ends: ~U[2026-12-19 15:00:00Z]
      }
    ]

    assert {:conflict, c} = Claims.check(live, {"23-y", ["path:test/support/fixtures/orders.ex"]})
    line = Claims.wait(c)

    assert line =~ "held by lane/rs22e-1219 on gate for change 34-x"
    assert line =~ "expected to end by 2026-12-19 15:00Z"
    assert Seat.cause(line) == "claim"
    assert %{"holder" => "34-x"} = Seat.holder([{"23-y", line}])
  end
end
