defmodule Axonn.Platform.BackupsContainerTest do
  @moduledoc """
  `deployment/FR-041`, `deployment/FR-042`, `deployment/FR-094`, `deployment/FR-098`: the backups role's scripts against
  PostgreSQL 18, pgBackRest, rclone, restic and Garage in
  `packages/lagrange_host/priv/molecule/Dockerfile.backups`, run once by `packages/lagrange_host/priv/molecule/backups-scenario.sh`.
  """
  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag timeout: 1_800_000

  @root Path.expand("../../..", __DIR__)
  @image "axonn-backups-test"

  setup_all do
    {out, code} =
      Gatehouse.HeavyRun.turn("backups scenario", fn ->
        {_built, 0} =
          System.cmd(
            "docker",
            [
              "build",
              "-q",
              "-t",
              @image,
              "-f",
              "packages/lagrange_host/priv/molecule/Dockerfile.backups",
              "packages/lagrange_host/priv/molecule"
            ],
            cd: @root,
            stderr_to_stdout: true
          )

        System.cmd(
          "docker",
          [
            "run",
            "--rm",
            "--network",
            "none",
            "--tmpfs",
            "/drill-small:size=64m",
            "--tmpfs",
            "/var/lib/demo/drill:size=1280m",
            "-v",
            "#{@root}/packages/lagrange_host/priv/ansible/roles:/roles:ro",
            "-v",
            "#{@root}/packages/lagrange_host/priv/molecule/backups-scenario.sh:/scenario.sh:ro",
            @image,
            "bash",
            "/scenario.sh"
          ],
          stderr_to_stdout: true
        )
      end)

    facts =
      for "fact " <> fact <- String.split(out, "\n"), into: %{} do
        [key, value] = String.split(fact, "=", parts: 2)
        {key, String.trim(value)}
      end

    if out =~ "No space left on device" do
      flunk(
        "precondition: the Docker VM's disk is too full to run this test. " <>
          "This is not a backups failure: free VM disk (`docker system df`, then remove " <>
          "unused test images and containers) and rerun.\n" <> out
      )
    end

    assert code == 0, out
    assert facts["done"] == "1", out
    {:ok, facts: facts, log: out}
  end

  @tag subject: "LagrangeHost/backups-stanzas-and-check"
  test "pgBackRest creates each stanza once and its check passes", %{facts: f, log: log} do
    for stanza <- ["platform", "tenants"] do
      assert f["stanza_created_#{stanza}"] == "1", log
      assert f["stanza_again_#{stanza}"] == "1", log
      assert f["check_#{stanza}"] == "0", log
    end

    assert f["full_backups"] == "0", log
  end

  @tag subject: "LagrangeHost/backups-point-in-time"
  test "deployment/FR-041/S1 -- a deleted row comes back from a point in time", %{
    facts: f,
    log: log
  } do
    assert f["pitr_exit"] == "0", log
    assert f["pitr_row"] == "1", log
    assert f["pitr_archive_mode"] == "off", log
  end

  @tag subject: "LagrangeHost/backups-copies-hold-no-plaintext"
  test "deployment/FR-041/S2 -- the copies hold no plaintext", %{facts: f, log: log} do
    assert String.to_integer(f["raw_files"]) > 0, log
    assert f["plaintext_hits"] == "0", log
  end

  @tag subject: "LagrangeHost/backups-deleted-asset-recovered"
  test "deployment/FR-041/S4 -- a deleted asset is recovered within retention", %{
    facts: f,
    log: log
  } do
    assert f["objects_sync_exit"] == "0", log
    assert f["objects_restore_exit"] == "0", log
    assert f["objects_recovered"] == "1", log
    assert f["objects_history_after_retention"] == "0", log
  end

  @tag subject: "deployment/FR-098/S5"
  test "deployment/FR-098/S5 -- every product's objects are synced", %{facts: f, log: log} do
    assert f["objects_sync_exit"] == "0", log
    assert f["objects_every_product"] == "t1/shop.bin", log
    assert f["objects_sync_skipped"] == "1", log
  end

  @tag subject: "LagrangeHost/backups-workspace-snapshot"
  test "a project workspace comes back from its snapshot with git fsck clean", %{
    facts: f,
    log: log
  } do
    assert f["files_snapshot_exit"] == "0", log
    assert f["files_restore_exit"] == "0", log
    assert f["files_fsck"] == "0", log
    assert f["files_head"] == "1", log
  end

  @tag subject: "LagrangeHost/backups-in-place-restore-refused"
  test "an in-place restore with the platform running is refused naming the unit", %{
    facts: f,
    log: log
  } do
    for kind <- ["files", "cluster"] do
      assert f["refusal_#{kind}_exit"] == "1", log
      assert f["refusal_#{kind}"] =~ "demo.service is running", log
    end

    assert f["refusal_slot_exit"] == "1", log
    assert f["refusal_slot"] =~ "shop@b.service is running", log
  end

  @tag subject: "LagrangeHost/restore-drill-under-write-load"
  test "deployment/FR-042/S1 -- a healthy drill under write load passes and records its times",
       %{facts: f, log: log} do
    assert f["drill_exit"] == "0", log
    last = Jason.decode!(f["drill_last"])
    assert last["result"] == "ok"
    assert Map.keys(last["restore_seconds"]) |> Enum.sort() == ["platform", "tenants"]
    assert f["drill_left_running"] == "0", log
  end

  @tag subject: ["LagrangeHost/backups-every-product", "deployment/FR-094/S3"]
  test "deployment/FR-094/S3 -- a backup covers every product", %{facts: f, log: log} do
    assert f["dumps_exit"] == "0", log
    assert f["dumps_files"] == "demo_prod.dump shop_prod.dump", log
    assert f["dumps_restorable"] == "1", log
    assert f["drill_exit"] == "0", log
    restored = Jason.decode!(f["drill_last"])["databases"]["platform"]
    assert "demo_prod" in restored and "shop_prod" in restored, log
  end

  @tag subject: ["LagrangeHost/backups-product-failure-isolated", "deployment/FR-094/S6"]
  test "deployment/FR-094/S6 -- one product's failed backup does not skip the others", %{
    facts: f,
    log: log
  } do
    assert f["dumps_broken_exit"] == "1", log
    assert f["dumps_broken_files"] == "demo_prod.dump", log

    assert f["dumps_signal"] =~
             "signal=product-dumps state=fail detail=dump failed for shop",
           log
  end

  @tag subject: "deployment/FR-145/S4"
  test "deployment/FR-145/S4 -- a dump for one product leaves the broken other", %{
    facts: f,
    log: log
  } do
    assert f["dumps_one_exit"] == "0", log
    assert f["dumps_one_files"] == "demo_prod.dump", log
  end

  @tag subject: "LagrangeHost/restore-drill-scratch-pushes-nothing"
  test "the drill's scratch clusters push nothing into production's archive", %{
    facts: f,
    log: log
  } do
    assert f["archive_foreign_timelines"] == "0", log
  end

  @tag subject: "LagrangeHost/restore-drill-ledger-row-checksums"
  test "deployment/FR-042/S3 -- a modified or lost ledger row fails naming database, table and both checksums",
       %{facts: f, log: log} do
    for kind <- ["modified", "deleted"] do
      assert f["drill_#{kind}_exit"] == "1", log

      assert f["drill_#{kind}"] =~
               ~r/platform\/demo: ledger public\.consumption_records checksum [0-9a-f]{32} differs from production's [0-9a-f]{32}/,
             log
    end

    assert f["drill_signal"] =~ "signal=restore-drill state=fail detail=platform/demo: ledger",
           log

    assert f["drill_signal"] =~ "user.err", log
  end

  @tag subject: "LagrangeHost/restore-drill-does-not-fit"
  test "deployment/FR-042/S4 -- a drill that does not fit reports both numbers and production answers",
       %{facts: f, log: log} do
    assert f["drill_small_exit"] == "1", log

    assert f["drill_small"] =~ ~r/did not run: \d+ bytes free under \/drill-small, \d+ needed/,
           log

    assert f["production_answers"] == "11", log
  end

  @tag subject: "LagrangeHost/restore-drill-wal-hole"
  test "deployment/FR-042/S2 -- a hole in the WAL archive fails the drill naming the cluster and the range",
       %{facts: f, log: log} do
    assert f["hole_setup"] == "0", log
    assert f["hole_segment"] =~ ~r/^[0-9A-F]{24}$/, log
    assert f["drill_hole_exit"] == "1", log

    assert f["drill_hole"] =~
             ~r/tenants: the WAL archive has a hole: recovery stopped at \S+, missing .+ \.\. .+ \(restore point drill-\d+\)/,
           log
  end
end
