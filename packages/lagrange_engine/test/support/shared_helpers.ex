defmodule Lagrange.Engine.Test.SharedHelpers do
  @moduledoc """
  Helpers shared by several of the engine's test modules. Import what a
  module uses with `import Lagrange.Engine.Test.SharedHelpers, only: [...]`.
  """

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  import Ecto.Query, only: [from: 2]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Platform.TestRepo

  def abandoned_run(label) do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: label)
    thread = Engine.open_thread!(tenant.id, project.id, %{title: label}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: label,
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    run = Engine.start_run!(run, %{current_stage: :shout}, scope: scope)

    thread
    |> Ecto.Changeset.change(state: :deleted)
    |> TestRepo.update!()

    run
  end

  def admit!(ctx, starting_stage) do
    Engine.admit_run!(
      %{
        tenant_id: ctx.tenant.id,
        thread_id: ctx.thread.id,
        project_id: ctx.project.id,
        starting_stage: starting_stage,
        instruction: "make the thing"
      },
      scope: ctx.scope
    )
  end

  def backdate!(gate) do
    gate
    |> Ecto.Changeset.change(expires_at: DateTime.add(DateTime.utc_now(), -60, :second))
    |> TestRepo.update!()
  end

  def delta_event(text) do
    %{
      "type" => "stream_event",
      "parent_tool_use_id" => nil,
      "session_id" => "ignored",
      "event" => %{
        "type" => "content_block_delta",
        "index" => 0,
        "delta" => %{"type" => "text_delta", "text" => text}
      }
    }
  end

  def invocation(text, subtype \\ "success") do
    session = "sess-#{System.unique_integer([:positive])}"

    %{
      text: text,
      events: [
        %{
          "type" => "system",
          "subtype" => "init",
          "apiKeySource" => "ANTHROPIC_API_KEY",
          "model" => "claude-sonnet-4-5-20250929",
          "session_id" => session
        },
        %{
          "type" => "result",
          "subtype" => subtype,
          "is_error" => false,
          "session_id" => session,
          "uuid" => Ash.UUID.generate(),
          "total_cost_usd" => 0.0021,
          "usage" => %{"input_tokens" => 11, "output_tokens" => 3},
          "result" => text
        }
        |> with_structured_output(text)
      ]
    }
  end

  @doc "Adds `text` to a result line as its `structured_output` when it is a JSON object (`agents/FR-281`)."
  def with_structured_output(result, text) when is_binary(text) do
    case Jason.decode(text) do
      {:ok, output} when is_map(output) -> Map.put(result, "structured_output", output)
      _not_an_object -> result
    end
  end

  def with_structured_output(result, _text), do: result

  def model_outputs(ctx) do
    ctx.run.id
    |> Engine.list_events_for_run!(scope: ctx.scope)
    |> Enum.filter(&(&1.kind == :model_output))
  end

  @doc "The application whose config holds `key`: `:lagrange_engine` for engine modules."
  def config_app(key) when is_atom(key) do
    case Module.split(key) do
      ["Lagrange", "Engine" | _] -> :lagrange_engine
      ["Lagrange", "Tracing" | _] -> :lagrange_engine
      ["Lagrange", "ModelAccess" | _] -> :lagrange_model_access
      ["Lagrange" | _] -> :lagrange_platform
      _ -> :axonn
    end
  rescue
    ArgumentError -> :axonn
  end

  def reload(record), do: Ash.get!(record.__struct__, record.id, authorize?: false)

  def result_line do
    ~s({"type":"result","subtype":"success","is_error":false,"result":"ok",) <>
      ~s("num_turns":1,"duration_ms":10,"total_cost_usd":0.01,) <>
      ~s("usage":{"input_tokens":11,"output_tokens":3},"uuid":"terminal"})
  end

  def stage!(ctx, run) do
    Engine.begin_stage!(
      %{run_id: run.id, role: run.current_stage, attempt: 1, input: %{"objective" => "go"}},
      scope: ctx.scope
    )
  end

  def stage_of(ctx) do
    [stage] = Engine.list_stages_for_run!(ctx.run.id, scope: ctx.scope)
    stage
  end

  def start_jobs(run) do
    TestRepo.all(
      from(j in Oban.Job,
        where: j.worker == "Lagrange.Engine.Workers.StageWorker" and j.args["run_id"] == ^run.id
      )
    )
  end
end
