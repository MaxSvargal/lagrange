defmodule Axonn.Promoted.InjectCredentialsNotOsEnv.PutEnvTest do
  @moduledoc "Promoted out of `inject-credentials-not-os-env` (`testing/FR-049/S5`): `precommit` refuses a raw OS env write in a test file."
  use ExUnit.Case, async: true

  @moduletag slow: "scans every test file"

  @put_env Ops.TestPutEnv

  describe "testing/FR-049/S5" do
    @describetag subject: "testing/FR-049/S5"
    @tag :tmp_dir
    test "a raw System.put_env and System.delete_env are named with their line and with_env/1",
         %{tmp_dir: dir} do
      file = Path.join(dir, "raw_os_env_test.exs")

      File.write!(file, """
      defmodule RawOsEnvTest do
        use ExUnit.Case, async: true
        test "writes the node's environment" do
          System.put_env("AXONN_CONTRACT_RAW", "x")
          System.delete_env("AXONN_CONTRACT_RAW")
        end
      end
      """)

      findings = apply(@put_env, :findings, [[file]])
      assert [put, delete] = Enum.sort_by(findings, & &1.line)
      assert {put.file, put.line} == {file, 4}
      assert {delete.file, delete.line} == {file, 5}
      assert put.detail =~ "with_env/1"
      assert delete.detail =~ "with_env/1"

      clean = Path.join(dir, "declared_test.exs")
      File.write!(clean, "defmodule DeclaredTest do\n  @moduletag env: %{\"K\" => \"v\"}\nend\n")
      assert apply(@put_env, :findings, [[clean]]) == []
    end

    @tag subject: "testing/FR-049/S5/no-test-file-outside-enumerated-sites"
    test "no test file outside the enumerated sites writes the OS environment" do
      assert @put_env |> apply(:main, [[]]) |> Enum.filter(&(&1 =~ "System.")) == []
    end
  end
end
