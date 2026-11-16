defmodule Lagrange.Observability.FiringAlertsTest do
  @moduledoc "`firing_alerts!/2` with an empty prefix lists every firing alert, as the deploy's health probe asks."
  use Lagrange.Observability.DataCase, async: true

  alias Lagrange.Observability.HostDrift

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "an empty prefix lists every firing alert", %{tmp_dir: dir} do
    path = Path.join(dir, "drift.json")

    File.write!(path, """
    {"checked_at": "2026-10-25T03:00:00Z", "changed": 1, "failed": 0,
     "findings": [{"role": "access", "task": "sshd drop-in", "diff": "+PermitRootLogin yes"}]}
    """)

    HostDrift.evaluate(path: path)

    assert ["host.drift"] =
             Enum.map(Lagrange.Observability.firing_alerts!("", authorize?: false), & &1.rule)

    assert [] = Lagrange.Observability.firing_alerts!("site.", authorize?: false)
  end
end
