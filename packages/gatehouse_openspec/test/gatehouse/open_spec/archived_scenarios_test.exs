defmodule Gatehouse.OpenSpec.ArchivedScenariosTest do
  # protects: every reader of a contract parses it (verification/FR-1047)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ArchivedScenarios

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @archive "openspec/changes/archive"

  defp declared(root) do
    root
    |> ArchivedScenarios.findings()
    |> Enum.map(& &1.message)
    |> Enum.filter(&(&1 =~ "with no row in"))
  end

  @tag scenario: "verification/FR-1047/S1"
  test "a flow-style entry with a quoted key declares its test as a block-style entry does",
       %{tmp_dir: root} do
    put(root, "#{@archive}/2026-01-01-flow/contract.yaml", """
    version: 1
    resources: []
    scenarios:
      - {id: billing/FR-001/S1, "test": contract/billing/charge_test.exs, app: lagrange_billing}
    """)

    put(root, "#{@archive}/2026-01-01-block/contract.yaml", """
    version: 1
    resources: []
    scenarios:
      - id: billing/FR-002/S1
        test: contract/billing/refund_test.exs
        app: lagrange_billing
    """)

    messages = declared(root)

    assert Enum.any?(
             messages,
             &(&1 =~ "2026-01-01-flow" and &1 =~ "contract/billing/charge_test.exs")
           )

    assert Enum.any?(
             messages,
             &(&1 =~ "2026-01-01-block" and &1 =~ "contract/billing/refund_test.exs")
           )
  end
end
