defmodule Lagrange.Engine.Roles.ResumeRoleSessionTest do
  @moduledoc """
  A role declaring `resumes_role_session` starts a new stage in the session of
  the run's latest finished stage of the same role, and is sent only what
  changed since; never another role's session.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Prompt.Fragment
  alias Lagrange.Engine.Prompt.Markers
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model
  alias Lagrange.Engine.Roles.PromptSections
  alias Lagrange.Engine.Test.Generators

  defmodule Pipeline do
    use Lagrange.Engine.Flow

    roles do
      role(:shout, label: "Shout", not_implemented: "a resume probe")
      role(:say, label: "Say", not_implemented: "a resume probe")
    end

    model do
      role_options(:shout,
        prompt: [
          sections: [Lagrange.Engine.Test.FixtureProduct.Sections],
          resumes_role_session: true
        ]
      )
    end

    pipeline do
      stage(:shout, next: {:role, :say})
      stage(:say, next: :complete)
    end
  end

  @task "Shout the report."
  @outline %{"title" => "Quarterly"}

  setup do
    run = %{running_run() | pipeline: Pipeline}
    first = %{"outline" => @outline}
    earlier = finished(run, :shout, 1, first, "shout-1", base(@task))
    %{run: run, earlier: earlier}
  end

  @tag subject: "Lagrange.Engine.Roles.Model/resumes-earlier-session-sent-what-changed"
  test "a new stage of the role resumes the earlier session and is sent only what changed",
       %{run: run} do
    context = context(run, %{"outline" => @outline, "notes" => [%{"detail" => "cite Q3"}]})

    assert Model.resumable_session(context) == "shout-1"

    {prompt, _digests} = PromptSections.build(base(@task), context, :execute)

    assert String.starts_with?(prompt, Fragment.render("fragment.resume.sent_back", "text", %{}))
    assert prompt =~ "- cite Q3"
    refute prompt =~ "Quarterly"
    refute prompt =~ @task
  end

  @tag subject: "Lagrange.Engine.Roles.Model/rewritten-task-reaches-resumed-prompt"
  test "a task rewritten since the earlier stage reaches the resumed prompt", %{run: run} do
    context = context(run, %{"outline" => %{"title" => "Yearly"}})

    {prompt, _digests} = PromptSections.build(base("Shout the yearly report."), context, :execute)

    assert prompt =~ "Shout the yearly report."
    assert prompt =~ "The report's outline is titled Yearly."
  end

  @tag subject: "Lagrange.Engine.Roles.Model/refused-resume-sends-whole-prompt"
  test "a launch whose resume was refused starts fresh and is sent the whole prompt",
       %{run: run} do
    context = %{context(run, %{"outline" => @outline}) | fresh?: true}

    assert Model.sent_back_from(context) == nil
    assert Model.resumable_session(context) == nil

    {prompt, _digests} = PromptSections.build(base(@task), context, :execute)

    assert prompt =~ @task
    assert prompt =~ "The report's outline is titled Quarterly."
  end

  @tag subject: "Lagrange.Engine.Roles.Model/sent-back-resume-carries-failures"
  test "a stage sent back and resumed is sent what was found wrong",
       %{run: run, earlier: earlier} do
    failures = ["the report cites no source", %{"line" => 2}]

    assert {:handoff, :shout, input, 2} =
             Lagrange.Engine.Pipeline.repair(
               registered(run),
               earlier,
               {:shout, nil},
               %{},
               failures
             )

    stage = begin(run, :shout, 2, Map.merge(input, %{"outline" => @outline}))
    context = %Context{run: run, scope: nil, stage: stage, role_module: nil}

    {prompt, _digests} = PromptSections.build(base(@task), context, :execute)

    assert prompt =~ "- the report cites no source\n- %{\"line\" => 2}"
    refute prompt =~ @task
  end

  @tag subject: "Lagrange.Engine.Roles.Model/never-resumes-another-role"
  test "a stage of another role finished later is never resumed", %{run: run} do
    finished(run, :say, 1, %{}, "say-1", base("Say it."))

    assert Model.resumable_session(context(run, %{"outline" => @outline})) == "shout-1"
  end

  @tag subject: "Lagrange.Engine.Roles.Model/undeclared-role-starts-fresh-session"
  test "a role not declaring the option starts a fresh session", %{run: run} do
    finished(run, :say, 1, %{}, "say-1", base("Say it."))
    stage = begin(run, :say, 2, %{})

    assert Model.resumable_session(%Context{run: run, scope: nil, stage: stage, role_module: nil}) ==
             nil
  end

  defp registered(run), do: %{run | pipeline: Lagrange.Engine.Test.FixtureProduct}

  defp base(task), do: "You shout.\n\n" <> Markers.task(task) <> Markers.runtime()

  defp context(run, input) do
    %Context{run: run, scope: nil, stage: begin(run, :shout, 2, input), role_module: nil}
  end

  defp begin(run, role, attempt, input) do
    Engine.begin_stage!(%{run_id: run.id, role: role, attempt: attempt, input: input},
      authorize?: false
    )
  end

  defp finished(run, role, attempt, input, session, prompt) do
    stage = begin(run, role, attempt, input)

    {_prompt, digests} =
      PromptSections.build(
        prompt,
        %Context{run: run, scope: nil, stage: stage, role_module: nil},
        :execute
      )

    stage
    |> Engine.record_harness_session!(session, authorize?: false)
    |> Engine.record_sent_sections!(digests, authorize?: false)
    |> Engine.finish_stage!(:ok, %{output: %{}}, authorize?: false)
  end

  defp running_run do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    uid = System.unique_integer([:positive])
    project = Generators.project(owner_ref: tenant.id, name: "resume-#{uid}")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "t-#{uid}"}, scope: scope)

    %{
      tenant_id: tenant.id,
      thread_id: thread.id,
      project_id: project.id,
      starting_stage: :shout,
      instruction: "a report",
      scope_snapshot: %{"tenant_id" => tenant.id}
    }
    |> Engine.admit_run!(scope: scope)
    |> Engine.start_run!(%{current_stage: :shout}, scope: scope)
  end
end
