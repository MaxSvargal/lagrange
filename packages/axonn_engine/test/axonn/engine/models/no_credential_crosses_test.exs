defmodule Axonn.Engine.Models.NoCredentialCrossesTest do
  @moduledoc """
  No credential crosses the engine's model port: the engine names a launch's
  provider, and the harness adapter turns it into the provider's variables
  (`agents/FR-441`).
  """
  use ExUnit.Case, async: true

  alias Axonn.Engine.Profiles
  alias Axonn.Engine.Profiles.Resolved

  describe "agents/FR-441 no credential crosses the model port" do
    @tag subject: "Axonn.Engine.Models/models-port-declares-no-provider"
    test "the models port declares no provider variables" do
      callbacks = Axonn.Engine.Models.behaviour_info(:callbacks)
      refute Enum.any?(callbacks, fn {name, _arity} -> name == :provider_env end)
      refute function_exported?(Axonn.Engine.Models, :provider_env, 2)
    end

    @tag subject: "Axonn.Engine.Profiles/launch-off-anthropic-carries-provider"
    test "a launch off anthropic carries the provider's name and no variables" do
      opts = Profiles.launch_opts(%Resolved{provider: :bedrock, tools: :default})

      assert opts[:provider] == :bedrock
      refute Keyword.has_key?(opts, :env)

      refute Keyword.has_key?(
               Profiles.launch_opts(%Resolved{provider: :anthropic, tools: :default}),
               :provider
             )
    end
  end
end
