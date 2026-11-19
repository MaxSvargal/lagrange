defmodule Lagrange.Engine.Flow.UnpricedSpendTest do
  @moduledoc """
  `model-access/FR-070/S3`: the estimated price of a call to the unpriced
  adapter model reaches the run's budget, so a step that calls it twice
  stops on the budget after the first call.

  Each call goes through `Lagrange.Engine.Roles.Model.complete/4`, so the
  reservation and its settlement are the model role's own.
  """
  # Sync: node_global -- the run's budget gate and the metering queue are shared.
  use Lagrange.Engine.Test.DataCase, async: false

  # protects: model-access/FR-070 -- a run's budget sees what an unpriced model's call cost

  @moduletag :capture_log

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.ModelAccess.Api

  @adapter %{
    "OPENAI_COMPATIBLE_BASE_URL" => "http://ru.example.test/v1",
    "OPENAI_COMPATIBLE_MODEL" => "local-ru",
    "OPENAI_COMPATIBLE_JURISDICTION" => "ru",
    "OPENAI_COMPATIBLE_USD_PER_MTOK" => nil
  }

  # Below one estimated call (24 USD for a million tokens each way), above
  # one turn's reservation, so the first call fits and the second does not.
  @budget Decimal.new(5)

  setup do
    :ok = Lagrange.Engine.Test.bind(Lagrange.Engine.Harness, Lagrange.ModelAccess.EngineHarness)
    LagrangeTestKit.Env.with_env(@adapter)

    with_config(:lagrange_model_access, [
      {Api, api_key: nil, req_options: [plug: {Req.Test, Api}, retry: false]}
    ])

    test = self()

    Req.Test.stub(Api, fn conn ->
      send(test, :adapter_called)

      Req.Test.json(conn, %{
        "id" => "chatcmpl-#{System.unique_integer([:positive])}",
        "model" => "local-ru",
        "choices" => [
          %{"message" => %{"role" => "assistant", "content" => "done"}, "finish_reason" => "stop"}
        ],
        "usage" => %{"prompt_tokens" => 1_000_000, "completion_tokens" => 1_000_000}
      })
    end)

    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.project(owner_ref: tenant.id, name: "unpriced-spend")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "spend"}, scope: scope)

    run =
      %{
        tenant_id: tenant.id,
        thread_id: thread.id,
        project_id: project.id,
        starting_stage: :shout,
        instruction: "summarise the counterparty",
        scope_snapshot: %{"tenant_id" => tenant.id},
        budget_usd: @budget
      }
      |> Engine.admit_run!(scope: scope)
      |> Engine.start_run!(%{current_stage: :shout}, scope: scope)

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :shout, pass: nil, attempt: 1, input: %{}},
        scope: scope
      )

    {:ok, scope: scope, run: run, stage: stage}
  end

  defp call(ctx) do
    run = Engine.get_run!(ctx.run.id, scope: ctx.scope)
    stage = Engine.get_stage!(ctx.stage.id, scope: ctx.scope)

    binding = %{
      model: "openai-compatible",
      provider: :openai_compatible,
      backend: :api,
      version: nil
    }

    context = %Context{
      run: run,
      stage: stage,
      scope: ctx.scope,
      role_module: nil,
      profiles: %Profiles.Context{tiers: %{fast: binding, balanced: binding, reasoning: binding}}
    }

    Model.complete(context, :execute, "Summarise the counterparty.")
  end

  @tag scenario: "model-access/FR-070/S3"
  test "a run whose budget is below one estimated call stops after the first call", ctx do
    assert {:ok, "done"} = call(ctx)
    assert_received :adapter_called

    assert {:stopped, :awaiting_input} = call(ctx)
    refute_received :adapter_called

    run = Engine.get_run!(ctx.run.id, scope: ctx.scope)
    assert Decimal.equal?(run.spent_usd, 24)
  end
end
