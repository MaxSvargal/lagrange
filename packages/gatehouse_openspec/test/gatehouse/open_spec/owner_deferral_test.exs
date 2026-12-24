defmodule Gatehouse.OpenSpec.OwnerDeferralTest do
  # protects: a dependent starts without a change the person defers by scope; tasks naming it stay held (verification/FR-10634)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.{Ready, Roadmap}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp open(root, id, yaml, tasks) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
    put(root, "openspec/changes/#{id}/tasks.md", tasks)
  end

  defp row(root, id), do: Enum.find(Roadmap.build(root).changes, &(&1.id == id))

  defp tree(root, hold) do
    config(root, [])
    open(root, "goldens", "status: approved\n" <> hold, "- [ ] 1.1 Record the parity goldens\n")

    open(
      root,
      "reports",
      "status: approved\ndepends_on: [goldens]\n",
      "- [ ] 1.1 Build the report in `lib/report.ex`\n" <>
        "- [ ] 1.2 Compare it with the goldens {after: goldens}\n"
    )
  end

  @tag scenario: "verification/FR-10634/S1"
  test "verification/FR-10634/S1 a scope deferral does not hold its dependent", %{tmp_dir: root} do
    hold = "1C parity goldens, deferred to v3 by the owner"
    tree(root, "hold: #{hold}\nhold_by: person\n")

    assert %{
             state: :startable,
             wave: 0,
             unmet_dependencies: [],
             starts_without: %{"goldens" => ^hold},
             held: %{"1.2" => ["goldens"]},
             free: ["1.1"]
           } = row(root, "reports")

    assert for(%{kind: :depends} = f <- Ready.change(root, "reports"), do: f) == []

    assert %{"1.2" => [{"goldens", "is deferred by the owner, " <> ^hold}]} =
             Ready.held(root, "reports")
  end

  @tag scenario: "verification/FR-10634/S1"
  test "verification/FR-10634/S1 the kind field and the Russian words make a scope deferral",
       %{tmp_dir: root} do
    tree(root, "hold: golden files\nhold_kind: scope\n")
    assert %{state: :startable} = row(root, "reports")

    tree(root, "hold: отложено владельцем до v3\n")
    assert %{state: :startable} = row(root, "reports")

    tree(root, "hold: не нужно для релиза\n")
    assert %{state: :startable} = row(root, "reports")

    tree(root, "hold: отложено владельцем до v3\nhold_by: owner\n")
    assert %{state: :startable} = row(root, "reports")
  end

  @tag scenario: "verification/FR-10634/S2"
  test "verification/FR-10634/S2 a hold that is not a scope deferral keeps holding",
       %{tmp_dir: root} do
    for hold <- [
          "hold: the build is broken\n",
          "hold: deferred to v3\nhold_kind: fault\n",
          "hold: deferred to v3\nhold_by: orchestrator\n"
        ] do
      tree(root, hold)

      assert %{state: :waiting, unmet_dependencies: ["goldens"], starts_without: without} =
               row(root, "reports")

      assert without == %{}
    end
  end
end
