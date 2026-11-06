defmodule LagrangeHost.AccountsShTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.expand("../priv/bin/accounts.sh", __DIR__)

  defp source(file) do
    System.cmd(
      "bash",
      [
        "-c",
        ". \"$0\" && printf '%s %s' \"$LAGRANGE_BUILD_USER\" \"$LAGRANGE_BUILD_HOME\"",
        @script
      ],
      env: [{"LAGRANGE_ACCOUNTS_ENV", file}],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-075/S1: a script reads the account names from the rendered file" do
    @describetag scenario: "deployment/FR-075/S1"

    test "a renamed build account reaches the script", %{tmp_dir: dir} do
      file = Path.join(dir, "accounts.env")
      File.write!(file, "LAGRANGE_BUILD_USER=renamed-ci\nLAGRANGE_BUILD_HOME=/srv/renamed-ci\n")

      assert {"renamed-ci /srv/renamed-ci", 0} = source(file)
    end

    test "a missing file stops the script and names the tag that renders it", %{tmp_dir: dir} do
      assert {out, 1} = source(Path.join(dir, "absent.env"))
      assert out =~ "--tags accounts_env"
    end
  end
end
