defmodule Lagrange.Hosting.EnvFileTest do
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.{Credentials, MaterializedApp}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  describe "a start whose environment file is unreadable" do
    test "the start script exits 2 and names the file", %{tmp_dir: workspace} do
      file = unreadable(workspace)

      {output, status} =
        System.cmd("sh", ["-c", MaterializedApp.start_script(workspace)], stderr_to_stdout: true)

      assert status == 2
      assert output =~ file
    end

    test "the failure detail names the file", %{tmp_dir: workspace} do
      file = unreadable(workspace)

      {output, 2} =
        System.cmd("sh", ["-c", MaterializedApp.start_script(workspace)], stderr_to_stdout: true)

      assert {:app_would_not_start, 2, detail} = MaterializedApp.would_not_start(2, output)
      assert detail =~ file
    end

    test "a silent failure, or one with other output, keeps the bare status" do
      assert {:app_would_not_start, 65} = MaterializedApp.would_not_start(65, "")

      assert {:app_would_not_start, 1} =
               MaterializedApp.would_not_start(
                 1,
                 "** (RuntimeError) DATABASE_URL=ecto://u:p@h/db\n"
               )
    end
  end

  defp unreadable(workspace) do
    file = Path.join(workspace, Credentials.env_file())
    File.write!(file, "X=1\n")
    File.chmod!(file, 0o000)
    file
  end
end
