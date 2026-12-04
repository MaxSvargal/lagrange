defmodule LagrangeHost.CiRunnerConfigTest do
  @moduledoc "`deployment/FR-280`: every CI job reaches the CI cluster without a `source` line."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @ci Path.join(LagrangeHost.package_roles(), "ci")

  test "the runner's template sets the cluster's host, port, superuser and password", %{
    tmp_dir: dir
  } do
    dest = Path.join(dir, "template.toml")

    {out, status} =
      System.cmd(
        @render,
        [
          Path.join(@ci, "templates/runner-template.toml.j2"),
          dest,
          "@" <> Path.join(@ci, "defaults/main.yml"),
          "lagrange_product=demo",
          "lagrange_release_name=demo"
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    text = File.read!(dest)

    assert text =~
             ~s|environment = ["LAGRANGE_DB_HOST=localhost", "LAGRANGE_DB_PORT=5435", "LAGRANGE_DB_SUPERUSER=demo-ci"]|

    assert text =~
             ~s|pre_build_script = 'if [ -r /var/lib/demo-ci/.ci-db-superpass ]; then export LAGRANGE_DB_SUPERPASS="$(cat /var/lib/demo-ci/.ci-db-superpass)"; fi'|
  end
end
