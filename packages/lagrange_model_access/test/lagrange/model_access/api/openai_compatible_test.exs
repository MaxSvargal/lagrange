defmodule Lagrange.ModelAccess.Api.OpenAICompatibleTest do
  @moduledoc """
  `model-access/FR-065`: a binding to an OpenAI-compatible endpoint runs on
  the `:api` kind through its own provider module, and its calls are
  metered in the same shape as an Anthropic call.
  """
  use Lagrange.Platform.DataCase, async: true
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Metering
  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Cli.Invoke

  @adapter %{
    "OPENAI_COMPATIBLE_BASE_URL" => "http://ru.example.test/v1",
    "OPENAI_COMPATIBLE_MODEL" => "local-ru",
    "OPENAI_COMPATIBLE_JURISDICTION" => "ru"
  }

  setup %{storage_path: root} do
    LagrangeTestKit.Env.with_env(@adapter)

    with_config(:lagrange_model_access, [
      {Api, api_key: nil, req_options: [plug: {Req.Test, Api}, retry: false]}
    ])

    workspace = Path.join(root, "workspace")
    File.mkdir_p!(workspace)

    {:ok,
     paths: %{storage_path: root, cwd: workspace},
     attribution: %{tenant_ref: Ash.UUID.generate(), stage_ref: "stage-1"}}
  end

  defp completion(usage) do
    {:ok, agent} = Agent.start_link(fn -> [] end)

    Req.Test.stub(Api, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      Agent.update(agent, &[{conn.request_path, JSON.decode!(body)} | &1])

      Req.Test.json(conn, %{
        "id" => "chatcmpl-1",
        "model" => "local-ru",
        "choices" => [
          %{"message" => %{"role" => "assistant", "content" => "done"}, "finish_reason" => "stop"}
        ],
        "usage" => usage
      })
    end)

    agent
  end

  describe "model-access/FR-065/S1: a self-hosted model is metered like any other" do
    @tag subject: "model-access/FR-065/S1"
    test "a call returning 1200 input and 300 output tokens records them against the tenant",
         ctx do
      agent = completion(%{"prompt_tokens" => 1200, "completion_tokens" => 300})

      assert {:ok, %{text: "done"}} =
               Invoke.invoke_metered(
                 Api,
                 "Summarise the counterparty.",
                 ctx.paths,
                 [
                   backend: :api,
                   provider: :openai_compatible,
                   model: "openai-compatible",
                   system: ["You summarise."]
                 ],
                 ctx.attribution
               )

      assert [{"/v1/chat/completions", sent}] = Agent.get(agent, & &1)
      assert sent["model"] == "local-ru"
      assert [%{"role" => "system"} | _] = sent["messages"]

      assert :ok = Lagrange.Platform.Test.settle()

      records =
        Metering.list_consumption!(
          authorize?: false,
          query: [filter: [tenant_ref: ctx.attribution.tenant_ref]]
        )

      units = Map.new(records, &{&1.unit, &1})

      assert Decimal.equal?(units.input_tokens.quantity, 1200)
      assert Decimal.equal?(units.output_tokens.quantity, 300)
      assert units.requests.backend_kind == :api
      assert units.requests.measurement == :platform_observed
      assert units.requests.backend_ref == "openai_compatible"
    end
  end
end
