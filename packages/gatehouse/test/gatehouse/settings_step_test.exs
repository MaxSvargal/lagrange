defmodule Gatehouse.SettingsStepTest do
  # protects: gates/FR-2001 the settings step runs on a diff that changes
  # `.gatehouse.exs` and refuses a file the running code does not load, with
  # the refusal's message.
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "gates/FR-2001/S1"
  test "the step judges a changed .gatehouse.exs and names what the running code refuses", %{
    tmp_dir: dir
  } do
    step = Gatehouse.Steps.step(:settings)
    assert step.paths == [".gatehouse.exs"]
    assert :settings in Gatehouse.Preset.steps(:product, :precommit)

    File.write!(Path.join(dir, ".gatehouse.exs"), "[no_such_setting: true]\n")
    assert {:error, message} = Gatehouse.Config.check(dir)
    assert message =~ Path.join(dir, ".gatehouse.exs")
    assert message =~ "no_such_setting"

    File.write!(Path.join(dir, ".gatehouse.exs"), "[no_such_setting: \n")
    assert {:error, _} = Gatehouse.Config.check(dir)

    File.write!(Path.join(dir, ".gatehouse.exs"), "[]\n")
    assert Gatehouse.Config.check(dir) == :ok
  end
end
