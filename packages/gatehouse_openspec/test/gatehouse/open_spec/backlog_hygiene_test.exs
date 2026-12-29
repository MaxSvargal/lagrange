defmodule Gatehouse.OpenSpec.BacklogHygieneTest do
  # protects: verification/FR-9125
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.BacklogHygiene

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)
    config(root, [])
    git_init(root)
    :ok
  end

  defp draft(root, id, why),
    do: change(root, id, %{"proposal.md" => "## Why\n\n#{why}\n\n## What Changes\n\n- x\n"})

  defp task(argv),
    do:
      fn -> Mix.Tasks.Gatehouse.Openspec.Backlog.run(argv) end
      |> capture_io()
      |> String.split("\n", trim: true)

  defp pairs(lines), do: Enum.filter(lines, &String.starts_with?(&1, "pair "))

  @tag scenario: "verification/FR-9125/S1"
  test "verification/FR-9125/S1 a near-duplicate pair is named once", %{tmp_dir: root} do
    draft(root, "bound-every-gate-wait", "A gate waits with no bound.")
    draft(root, "bound-every-gate-wait-and-say-why", "The reason is not said.")
    draft(root, "bound-the-host", "Disks fill.")
    draft(root, "name-the-host", "Machines are anonymous.")
    commit(root, "drafts")

    assert [pair] = pairs(task(["--hygiene"]))

    assert pair =~
             ~r/^pair bound-every-gate-wait bound-every-gate-wait-and-say-why \d+\.\d \d+\.\d$/
  end

  test "two proposals of unlike names pair by their score, once", %{tmp_dir: root} do
    words = "ferry harbour lantern tide pilot anchor"
    draft(root, "light-the-pier", words)
    draft(root, "guide-each-boat", words)
    draft(root, "name-the-host", "Machines are anonymous.")
    commit(root, "drafts")

    assert [%{a: "guide-each-boat", b: "light-the-pier"}] =
             BacklogHygiene.pairs(root, pair_threshold: 0.5)

    assert BacklogHygiene.pairs(root, pair_threshold: 100.0) == []
  end

  test "a change with no commit and no run in 30 days is stale", %{tmp_dir: root} do
    draft(root, "name-the-host", "Machines are anonymous.")
    draft(root, "light-the-pier", "The pier is dark.")
    commit(root, "drafts")
    draft(root, "guide-each-boat", "Not committed yet.")

    now = DateTime.utc_now()
    later = DateTime.add(now, 31, :day)

    assert BacklogHygiene.stale(root, now: now) == []

    assert [%{change: "light-the-pier"}, %{change: "name-the-host"}] =
             BacklogHygiene.stale(root, now: later)

    assert [%{change: "light-the-pier"}] =
             BacklogHygiene.stale(root, now: later, ran: ["name-the-host"])
  end
end
