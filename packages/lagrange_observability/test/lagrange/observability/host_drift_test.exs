defmodule Lagrange.Observability.HostDriftTest do
  @moduledoc """
  `deployment/FR-033/S1`: a drift summary with a change fires
  `host.drift` and names the role and task; a clean one resolves it.
  """
  use Lagrange.Observability.DataCase, async: true

  alias Lagrange.Observability.Alert
  alias Lagrange.Observability.HostDrift

  @tag scenario: "deployment/FR-033/S1"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a hand-edited drop-in fires the alert with its role and task, and a clean pass resolves it",
       %{tmp_dir: dir} do
    path = Path.join(dir, "drift.json")

    File.write!(path, """
    {"checked_at": "2026-10-25T03:00:00Z", "changed": 1, "failed": 0,
     "findings": [{"role": "access", "task": "sshd drop-in", "diff": "-PermitRootLogin no\\n+PermitRootLogin yes"}]}
    """)

    assert %{changed: 1, findings: [%{"role" => "access", "task" => "sshd drop-in"}]} =
             HostDrift.evaluate(path: path)

    alert = Ash.get!(Alert, %{rule: "host.drift"}, authorize?: false)
    assert alert.state == :firing
    assert_in_delta alert.burn, 1.0, 0.001

    File.write!(
      path,
      ~s({"checked_at": "2026-10-26T03:00:00Z", "changed": 0, "failed": 0, "findings": []})
    )

    HostDrift.evaluate(path: path)
    assert Ash.get!(Alert, %{rule: "host.drift"}, authorize?: false).state == :resolved
  end

  test "a host with no summary raises nothing" do
    assert HostDrift.evaluate(path: "/nonexistent/drift.json") == nil
  end
end
