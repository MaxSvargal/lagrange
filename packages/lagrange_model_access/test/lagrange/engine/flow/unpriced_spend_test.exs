defmodule Lagrange.Engine.Flow.UnpricedSpendTest do
  @moduledoc """
  `model-access/FR-070/S3`: the estimated price of a call to the unpriced
  adapter model reaches the run's budget, so a step that calls it twice
  stops on the budget after the first call.

  Each call goes the way the model role takes it: `Budget.open_call/2`
  reserves, the `:api` loop runs with that reservation as
  `max_budget_usd`, and `Budget.settle/4` settles the result's
  `total_cost_usd`, as `RecordInvocation` does.
  """
  # Sync: node_global -- the run's budget gate and the metering queue are shared.
  use Lagrange.Engine.Test.DataCase, async: false
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  # protects: model-access/FR-070 -- a run's budget sees what an unpriced model's call cost

  @moduletag :capture_log

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Budget
  alias Lagrange.Engine.Profiles.Resolved
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Cli.Invoke

  @adapter %{
    "OPENAI_COMPATIBLE_BASE_URL" => "http://ru.example.test/v1",
    "OPENAI_COMPATIBLE_MODEL" => "local-ru",
    "OPENAI_COMPATIBLE_JURISDICTION" => "ru",
    "OPENAI_COMPATIBLE_USD_PER_MTOK" => nil
  }

  # Below one estimated call (24 USD for a million tokens each way), above
  # one turn's reservation, so the first call fits and the second does not.
  @budget Decimal.new(5)

  setup %{storage_path: root} do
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

    workspace = Path.join(root, "workspace")
    File.mkdir_p!(workspace)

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

    {:ok,
     scope: scope,
     run: run,
     stage: stage,
     paths: %{storage_path: root, cwd: workspace},
     attribution: %{tenant_ref: tenant.id, run_ref: run.id, stage_ref: stage.id}}
  end

  # One model call, as the model role makes it: reserve, launch under the
  # reservation, settle what the result says it cost.
  defp call(ctx) do
    run = Engine.get_run!(ctx.run.id, scope: ctx.scope)
    context = %Context{run: run, stage: ctx.stage, scope: ctx.scope, role_module: nil}
    resolved = %Resolved{subject: "shout", tier: :balanced, max_turns: 4}

    with {:ok, reserved} <- Budget.open_call(context, resolved) do
      {:ok, %{events: events}} =
        Invoke.invoke_metered(
          Api,
          "Summarise the counterparty.",
          ctx.paths,
          [
            backend: :api,
            provider: :openai_compatible,
            model: "openai-compatible",
            system: ["You summarise."],
            max_budget_usd: Decimal.to_float(reserved)
          ],
          ctx.attribution
        )

      actual = Decimal.from_float(Wire.raw_result(events)["total_cost_usd"] * 1.0)
      {:ok, _run} = Budget.settle(run, ctx.stage, reserved, actual)
      :called
    end
  end

  @tag scenario: "model-access/FR-070/S3"
  test "a run whose budget is below one estimated call stops after the first call", ctx do
    assert :called = call(ctx)
    assert_received :adapter_called

    assert :parked = call(ctx)
    refute_received :adapter_called

    run = Engine.get_run!(ctx.run.id, scope: ctx.scope)
    assert Decimal.equal?(run.spent_usd, 24)
  end
end
