defmodule LagrangeGen.TestHygienePutEnvTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "a test that writes the application environment is a hit naming with_config and Owner.allow",
       %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "test"))

    File.write!(Path.join(dir, "test/worker_test.exs"), """
    defmodule MyApp.WorkerTest do
      use ExUnit.Case

      test "the worker reads the key" do
        Application.put_env(:lagrange_payments, :providers, ["fake"])
      end
    end
    """)

    assert [%{rule: "put_env", line: 5, message: message}] =
             LagrangeGen.TestHygiene.Check.findings(dir)

    assert message =~ "LagrangeTestKit.Config.with_config/2"
    assert message =~ "LagrangeTestKit.Owner.allow/2"
  end
end
