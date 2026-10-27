defmodule Lagrange.Engine.Models.NoCredentialCrossesTest do
  @moduledoc """
  No credential crosses the engine's model port: the engine names a launch's
  provider, and the harness adapter turns it into the provider's env vars
  (`engine/FR-441`).
  """
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Invoke

  describe "engine/FR-441 no credential crosses the model port" do
    @tag subject: "Lagrange.ModelAccess.Cli.Invoke/adapter-puts-provider-s-env-vars"
    test "the adapter puts the provider's env vars before the caller's, which wins" do
      getenv = fn
        "AWS_REGION" -> "eu-west-1"
        "AWS_ACCESS_KEY_ID" -> "platform-id"
        _other -> nil
      end

      opts =
        Invoke.with_provider([provider: :bedrock, env: [{"AWS_REGION", "us-east-1"}]], getenv)

      refute Keyword.has_key?(opts, :provider)

      assert opts[:env] == [
               {"CLAUDE_CODE_USE_BEDROCK", "1"},
               {"AWS_REGION", "eu-west-1"},
               {"AWS_ACCESS_KEY_ID", "platform-id"},
               {"AWS_REGION", "us-east-1"}
             ]

      assert Invoke.with_provider([model: "m"], getenv) == [model: "m"]
    end
  end
end
