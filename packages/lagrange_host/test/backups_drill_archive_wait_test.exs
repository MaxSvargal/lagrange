defmodule LagrangeHost.BackupsDrillArchiveWaitTest do
  @moduledoc """
  The restore drill starts recovery only once the WAL segment holding its restore point is in the
  archive (`deployment/FR-254`). Runs the rendered drill's `wait_archived` against a fake
  `pg_stat_archiver`.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @template Path.join(@roles, "backups/templates/product-restore-drill.j2")

  @harness """
  import json, sys
  source = open(sys.argv[1]).read().rsplit("main()", 1)[0]
  scenario = json.loads(sys.argv[2])
  ns = {"__name__": "drill"}
  exec(source, ns)

  clock = [0.0]
  archived = list(scenario["archived"])
  asked = []

  def psql(host, port, db, sql):
      if "pg_walfile_name" in sql:
          return [["000000010000000000000004"]]
      asked.append(sql)
      return [[archived.pop(0) if len(archived) > 1 else archived[0]]]

  ns["psql"] = psql
  ns["time"].time = lambda: clock[0]
  ns["time"].sleep = lambda s: clock.__setitem__(0, clock[0] + s)
  ns["ARCHIVE_WAIT_SECONDS"] = scenario["bound"]
  try:
      ns["wait_archived"]("tenants", 5433, "20261108005311", "0/4009160")
      print(json.dumps({"result": "ok", "polls": len(asked), "waited": clock[0]}))
  except ns["Failed"] as e:
      print(json.dumps({"result": "failed", "message": str(e), "waited": clock[0]}))
  """

  defp wait(ctx, scenario) do
    drill = Path.join(ctx.tmp_dir, "drill.py")

    {out, 0} =
      System.cmd(
        @render,
        [
          @template,
          drill,
          "@#{@roles}/backups/defaults/main.yml",
          "@#{@roles}/platform/defaults/main.yml",
          "@#{@roles}/storage/defaults/main.yml",
          "lagrange_product=demo",
          "lagrange_pg_version=18",
          "lagrange_db_socket=/run/postgresql",
          ~s({"lagrange_db_clusters": [{"name": "tenants", "role": "tenants", "port": 5433}]})
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert out =~ "SUCCESS" or out =~ "CHANGED", out

    harness = Path.join(ctx.tmp_dir, "harness.py")
    File.write!(harness, @harness)

    {json, 0} = System.cmd("python3", ["-I", harness, drill, Jason.encode!(scenario)])
    Jason.decode!(json)
  end

  @tag subject: "deployment/FR-254/S1"
  test "recovery waits for the segment holding the restore point to reach the archive", ctx do
    archived = [
      "",
      "000000010000000000000002",
      "000000010000000000000003",
      "000000010000000000000004"
    ]

    assert %{"result" => "ok", "polls" => 4, "waited" => waited} =
             wait(ctx, %{archived: archived, bound: 300})

    assert waited == 3.0
  end

  @tag subject: "deployment/FR-254/S2"
  test "a segment that never arrives fails the drill naming it, within the bound", ctx do
    assert %{"result" => "failed", "message" => message, "waited" => waited} =
             wait(ctx, %{archived: ["000000010000000000000003"], bound: 30})

    assert message =~
             "tenants: WAL segment 000000010000000000000004 holding restore point drill-20261108005311 was not archived within 30 seconds"

    assert message =~ "last archived: 000000010000000000000003"
    assert waited >= 30.0 and waited < 40.0
  end
end
