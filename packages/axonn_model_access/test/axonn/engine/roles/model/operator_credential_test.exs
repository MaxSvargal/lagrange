defmodule Axonn.Engine.Roles.Model.OperatorCredentialTest do
  @moduledoc """
  The production credential channel, asserted in both directions.

  `Axonn.ModelAccess.Cli.Invoke.operator_credential_env_names/0` is
  `Application.compile_env/3`, so it is `[]` in every build but `:prod` and this
  suite can only ever see the closed side of the gate. Asserting only that side
  would pass just as happily against a `:prod` build whose config line was
  deleted -- which is the defect that left production unable to authenticate at
  all. So the reading is split out as `credentials_from_env/1` and driven here
  with names of this test's own, and the gate is asserted separately as the one
  fact a non-prod build can establish about itself.
  """
  use ExUnit.Case, async: true
  # guards: fbf70c448, a production run launches the agent CLI with no credential

  alias Axonn.ModelAccess.Cli.Invoke

  describe "operator_credential_env_names/0" do
    @tag subject: "Axonn.ModelAccess.Cli.Invoke/empty-outside-prod-so-no"
    test "is empty outside :prod, so no non-production build has this channel" do
      refute Mix.env() == :prod
      assert Invoke.operator_credential_env_names() == []
    end
  end

  describe "credentials_from_env/1" do
    @tag subject: "Axonn.ModelAccess.Cli.Invoke/reads-set-name-into-env"
    test "reads a set name into an :env pair" do
      name = unique_name()
      System.put_env(name, "a-credential")
      on_exit(fn -> System.delete_env(name) end)

      assert Invoke.credentials_from_env([name]) == [{name, "a-credential"}]
    end

    @tag subject: "Axonn.ModelAccess.Cli.Invoke/drops-unset-name-rather-than"
    test "drops an unset name rather than forwarding nil" do
      assert Invoke.credentials_from_env([unique_name()]) == []
    end

    @tag subject: "Axonn.ModelAccess.Cli.Invoke/drops-empty-name-rather-than"
    test "drops an EMPTY name rather than forwarding \"\"" do
      # An empty value counts as supplied to `Cli.Env.credential_supplied?/1`,
      # so forwarding it would report an authentication failure from the harness
      # instead of `:unauthenticated` from the gate -- the same defect, one layer
      # further from the fix.
      name = unique_name()
      System.put_env(name, "")
      on_exit(fn -> System.delete_env(name) end)

      assert Invoke.credentials_from_env([name]) == []
    end
  end

  describe "opts/2" do
    @tag subject: "Axonn.ModelAccess.Cli.Invoke/leaves-caller-s-own-env"
    test "leaves a caller's own :env untouched when this build forwards nothing" do
      opts = [env: [{"CLAUDE_CODE_OAUTH_TOKEN", "the-caller's"}]]

      assert Invoke.opts(opts, Invoke.credential_sources()) == opts
    end
  end

  defp unique_name, do: "AXONN_TEST_CREDENTIAL_#{System.unique_integer([:positive])}"
end
