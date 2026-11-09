defmodule LagrangeGen.TestHygieneSandboxTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "a test that sets the sandbox's mode or checks out by hand is a hit naming the kit option",
       %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "test"))

    File.write!(Path.join(dir, "test/shared_test.exs"), """
    defmodule MyAppWeb.SharedTest do
      use ExUnit.Case

      setup do
        :ok = Ecto.Adapters.SQL.Sandbox.checkout(MyApp.Repo)
        Ecto.Adapters.SQL.Sandbox.mode(MyApp.Repo, {:shared, self()})
        Ecto.Adapters.SQL.Sandbox.allow(MyApp.Repo, self(), spawn(fn -> :ok end))
        :ok
      end
    end
    """)

    assert [
             %{rule: "sandbox", line: 5, message: message},
             %{rule: "sandbox", line: 6},
             %{rule: "sandbox", line: 7}
           ] = LagrangeGen.TestHygiene.Check.findings(dir)

    assert message =~ "LagrangeTestKit's `sandbox:` option"
    assert message =~ "the test kit owns checkout and mode"
  end
end
