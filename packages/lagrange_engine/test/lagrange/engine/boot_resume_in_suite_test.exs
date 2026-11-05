defmodule Lagrange.Engine.BootResumeInSuiteTest do
  @moduledoc """
  The engine's own suite starts no boot task that reads the database outside
  the sandbox. The resume of interrupted steps runs at boot, before any test
  owns a connection, so in a suite it raises `DBConnection.OwnershipError`
  from `Lagrange.Platform`. The engine's `suite/0` switches it off for every
  product, model access or not.
  """
  use ExUnit.Case, async: true
  # guards: a boot task of the engine reads no row outside a test's sandbox

  @tag subject: "Lagrange.Engine.Kernel#suite-switches-boot-resume-off"
  test "the engine's suite switches the boot resume off" do
    assert {:lagrange_model_access, :resume_interrupted_steps?, false} in Lagrange.Engine.Kernel.suite()[
             :config
           ]

    refute Lagrange.Config.get_env(:lagrange_model_access, :resume_interrupted_steps?, true)
  end
end
