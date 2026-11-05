defmodule Lagrange.ModelAccess.ResidentBindingTest do
  @moduledoc """
  `model-access/FR-064`: a step that sends a class the deployment's
  residency names binds only a binding in an allowed jurisdiction, and
  fails with `:no_resident_provider` before any request when none is left.
  `model-access/FR-065/S2`: a step that calls tools never resolves to the
  adapter, whose model does not support tool use.
  """
  use ExUnit.Case, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Lagrange.ModelAccess.TestSupport.ApiProviderStub

  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Roles
  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.EngineModels

  @reader "reader.size"
  @adapter %{
    "OPENAI_COMPATIBLE_BASE_URL" => "http://ru.example.test/v1",
    "OPENAI_COMPATIBLE_MODEL" => "local-ru",
    "OPENAI_COMPATIBLE_JURISDICTION" => "ru"
  }

  defmodule SendsPersonal do
    @moduledoc "A role whose every call sends `:personal`."
    def __sends__(_call), do: [:personal]
    def role, do: :shout
  end

  setup do
    with_config(:lagrange_model_access, %{residency: [personal: [:ru]]})
  end

  defp resolve(sends) do
    context = Loader.context(nil, @reader)
    Profiles.resolve(@reader, %{context | sends: sends})
  end

  describe "model-access/FR-064/S1: personal data stays in the country" do
    @tag subject: "model-access/FR-064/S1"
    test "a step that sends :personal binds the :ru binding over the :us one" do
      LagrangeTestKit.Env.with_env(@adapter)

      resolved = resolve([:personal])

      assert resolved.provider == :openai_compatible
      assert resolved.backend == :api
      assert resolved.fallback_model == nil
      assert resolved.refusal == nil
    end

    @tag subject: "model-access/FR-064/S1/unclassified-step-unaffected"
    test "a step that sends nothing the residency names binds the tier as before" do
      LagrangeTestKit.Env.with_env(@adapter)

      assert %{provider: :anthropic, refusal: nil} = resolve([])
      assert %{provider: :anthropic, refusal: nil} = resolve([:public])
    end
  end

  describe "model-access/FR-065/S2: a tool step stays off the adapter" do
    @tag subject: "model-access/FR-065/S2"
    test "a step that calls tools under a :ru-only residency fails naming the missing tool use" do
      LagrangeTestKit.Env.with_env(@adapter)

      binding = %{model: "claude-sonnet-5-5", provider: :anthropic, backend: :api, version: nil}
      tiers = %{fast: binding, balanced: binding, reasoning: binding}

      context = %Profiles.Context{
        tiers: tiers,
        sends: [:personal],
        residency: EngineModels.residency(),
        candidates: Map.new(tiers, fn {tier, b} -> {tier, EngineModels.candidates(b)} end)
      }

      resolved = Profiles.resolve("shout.execute", context)

      assert resolved.tools == :default

      assert {:no_resident_provider, %{allowed: [:ru], missing: [:tool_use]}} =
               resolved.refusal
    end
  end

  describe "model-access/FR-063/S3: an unmapped region under a residency" do
    @tag scenario: "model-access/FR-063/S3"
    test "a step resolves to the :eu binding, never to the one in ap-northeast-1" do
      LagrangeTestKit.Env.with_env(%{
        "AWS_REGION" => "ap-northeast-1",
        "AWS_BEARER_TOKEN_BEDROCK" => "t",
        "ANTHROPIC_VERTEX_PROJECT_ID" => "p",
        "CLOUD_ML_REGION" => "europe-west1"
      })

      with_config(:lagrange_model_access, %{residency: [personal: [:eu], public: [:eu]]})

      binding = %{
        model: "claude-sonnet-5-5",
        provider: :bedrock,
        backend: :delegated_cli,
        version: nil
      }

      tiers = %{fast: binding, balanced: binding, reasoning: binding}
      candidates = Map.new(tiers, fn {tier, b} -> {tier, EngineModels.candidates(b)} end)

      assert Enum.any?(candidates.balanced, &(&1.provider == :bedrock)),
             "the unmapped binding is a candidate, so the residency is what keeps it out"

      context = %Profiles.Context{
        tiers: tiers,
        sends: [:personal],
        residency: EngineModels.residency(),
        candidates: candidates
      }

      for subject <- [@reader, "shout.execute"] do
        resolved = Profiles.resolve(subject, context)
        assert resolved.provider == :vertex
        assert resolved.refusal == nil
      end
    end
  end

  describe "model-access/FR-064/S2: no resident binding, no call" do
    @tag subject: "model-access/FR-064/S2"
    test "only a :us binding: the step fails with :no_resident_provider and sends nothing" do
      with_config(:lagrange_model_access, [
        {Api, api_key: "test", req_options: [plug: {Req.Test, Api}]}
      ])

      agent = script([{:text, "never"}])
      binding = %{model: "claude-sonnet-5-5", provider: :anthropic, backend: :api, version: nil}
      tiers = %{fast: binding, balanced: binding, reasoning: binding}

      profiles = %Profiles.Context{
        tiers: tiers,
        residency: EngineModels.residency(),
        candidates: Map.new(tiers, fn {tier, b} -> {tier, EngineModels.candidates(b)} end)
      }

      context = %Roles.Context{
        run: %Lagrange.Engine.Run{id: Ecto.UUID.generate(), tenant_id: Ecto.UUID.generate()},
        stage: %Lagrange.Engine.Stage{id: Ecto.UUID.generate(), role: :shout, attempt: 1},
        scope: nil,
        role_module: SendsPersonal,
        profiles: profiles
      }

      assert {:error, {:no_resident_provider, details}} =
               Roles.Model.complete(context, :execute, "Call the counterparty.")

      assert details.classes == [:personal]
      assert details.allowed == [:ru]
      assert requests(agent) == []
    end
  end
end
