defmodule Lagrange.Promoted.RouteAndExperiment.ExperimentPageTest do
  @moduledoc """
  Promoted out of the archived change route-and-experiment.

  `admin-console/FR-030`: the experiment page shows each guardrail's
  control value, treatment value and threshold once every arm has its
  minimum runs; a read-only operator sees a draft and no control to start
  it; an operator who configures agents defines, arms and starts one from
  the page; and the run page names the run's route, its decider, the
  reason and its arm.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Operators.AuditEvent
  alias Lagrange.Platform.TestSupport.Generators

  setup %{conn: conn} do
    writer = Lagrange.Operators.grant_agent_configuration!(enrolled_operator(), authorize?: false)
    %{conn: conn, writer: writer}
  end

  defp draft(operator, opts \\ []) do
    experiment =
      Engine.define_experiment!(
        %{
          key: "planner-#{System.unique_integer([:positive])}",
          hypothesis: "the planner is not needed for most changes",
          routes: [:report],
          allocation_percent: 0,
          min_runs_per_arm: Keyword.get(opts, :min_runs, 2),
          reason: "contract"
        },
        actor: operator
      )

    arms =
      for {key, control?} <- [{"control", true}, {"no-planner", false}], into: %{} do
        {key,
         Engine.add_experiment_arm!(
           %{experiment_id: experiment.id, key: key, control?: control?, reason: "contract"},
           actor: operator
         )}
      end

    {experiment, arms}
  end

  defp finished_runs(arm, states) do
    {tenant, scope} = Generators.Tenancy.tenant_with_scope()

    for {state, n} <- Enum.with_index(states) do
      project =
        Lagrange.Engine.Test.Generators.project(
          owner_ref: tenant.id,
          name: "experiment-#{n}-#{arm.key}"
        )

      thread = Engine.open_thread!(tenant.id, project.id, %{title: "experiment"}, scope: scope)

      run =
        Engine.admit_run!(
          %{
            tenant_id: tenant.id,
            thread_id: thread.id,
            project_id: project.id,
            route: :report,
            instruction: "add a pricing page",
            environment_id: Ash.UUID.generate()
          },
          scope: scope
        )

      started = DateTime.add(DateTime.utc_now(), -120, :second)

      Ash.Seed.update!(run, %{
        experiment_arm_id: arm.id,
        state: state,
        started_at: started,
        terminated_at: DateTime.add(started, 60, :second)
      })
    end
  end

  describe "admin-console/FR-030/S1" do
    @tag subject:
           "LagrangeAdminWeb.ExperimentLive.Page/each-guardrail-shows-control-s-value-treatment"
    test "each guardrail shows control's value, treatment's value and the threshold", ctx do
      {experiment, arms} = draft(ctx.writer)
      {:ok, experiment} = Engine.start_experiment(experiment, %{reason: "go"}, actor: ctx.writer)

      finished_runs(arms["control"], [:completed, :completed, :completed])
      finished_runs(arms["no-planner"], [:completed, :failed, :completed])

      {:ok, view, _html} =
        live(sign_in(ctx.conn, ctx.writer), "/agents/experiments/#{experiment.id}")

      render_async(view)

      failure = view |> element("[data-guardrail='failure_rate'][data-arm='no-planner']")
      assert render(failure) =~ "Failure rate"

      assert view
             |> element("[data-guardrail='failure_rate'] [data-figure='control']")
             |> render() =~ "0.0%"

      assert view
             |> element("[data-guardrail='failure_rate'] [data-figure='treatment']")
             |> render() =~ "33.3%"

      assert view
             |> element("[data-guardrail='failure_rate'] [data-figure='threshold']")
             |> render() =~ "+5.0 points"

      assert view
             |> element("[data-guardrail='wall_rate'] [data-figure='threshold']")
             |> render() =~ "+10.0 points"

      assert view
             |> element("[data-guardrail='cost_ratio'] [data-figure='threshold']")
             |> render() =~ "1.5× control"

      refute render(element(view, "#guardrails")) =~ "too few runs to compare"
      assert view |> element("[data-arm='no-planner'] [data-figure='runs']") |> render() =~ "3"
    end

    @tag subject: "LagrangeAdminWeb.ExperimentLive.Page/below-the-minimum-runs-a-figure-says"
    test "below the minimum runs, a figure says too few runs to compare", ctx do
      {experiment, arms} = draft(ctx.writer, min_runs: 30)
      {:ok, experiment} = Engine.start_experiment(experiment, %{reason: "go"}, actor: ctx.writer)
      finished_runs(arms["control"], [:completed, :completed])

      {:ok, view, _html} =
        live(sign_in(ctx.conn, ctx.writer), "/agents/experiments/#{experiment.id}")

      render_async(view)

      assert view
             |> element("[data-guardrail='failure_rate'] [data-figure='bound']")
             |> render() =~ "too few runs to compare"

      assert view
             |> element("tr[data-arm='control'] [data-figure='wall-rate']")
             |> render() =~ "too few runs to compare"
    end

    @tag subject: "LagrangeAdminWeb.ExperimentLive.Page/a-stopped-experiment-shows-why-it-stopped"
    test "a stopped experiment shows why it stopped", ctx do
      {experiment, _arms} = draft(ctx.writer)
      {:ok, experiment} = Engine.start_experiment(experiment, %{reason: "go"}, actor: ctx.writer)

      facts = %{
        "guardrail" => "wall_rate",
        "arm" => "no-planner",
        "treatment_value" => 0.4,
        "control_value" => 0.1,
        "lower_bound" => 0.15,
        "threshold" => 0.1
      }

      {:ok, experiment} =
        Engine.stop_experiment(
          experiment,
          %{stopped_by: :guardrail, stop_code: :wall_rate, stop_facts: facts, reason: "guard"},
          actor: ctx.writer
        )

      {:ok, view, _html} =
        live(sign_in(ctx.conn, ctx.writer), "/agents/experiments/#{experiment.id}")

      render_async(view)

      line = view |> element("#stop-reason") |> render()

      assert line =~ "Stopped by the guardrail"
      assert line =~ "Wall rate of no-planner"
      assert line =~ "40.0%"
    end
  end

  @tag subject: "admin-console/FR-030/the-page-listens-where-the-guardrail-broadcasts"
  test "the page subscribes on the engine's PubSub, which the guardrail broadcasts on", ctx do
    {experiment, _arms} = draft(ctx.writer)

    {:ok, view, _html} =
      live(sign_in(ctx.conn, ctx.writer), "/agents/experiments/#{experiment.id}")

    listeners = fn pubsub ->
      pubsub
      |> Registry.lookup(Lagrange.Engine.Evals.Experiments.topic())
      |> Enum.map(&elem(&1, 0))
    end

    assert view.pid in listeners.(Lagrange.Engine.PubSub)
    refute view.pid in listeners.(Lagrange.Platform.Config.pubsub())
  end

  describe "admin-console/FR-030/S2" do
    @tag subject: "LagrangeAdminWeb.ExperimentLive.Page/a-read-only-operator-sees-a-draft"
    test "a read-only operator sees a draft and no control to start it", ctx do
      {experiment, _arms} = draft(ctx.writer)
      conn = sign_in(ctx.conn, enrolled_operator())

      {:ok, view, _html} = live(conn, "/agents/experiments/#{experiment.id}")
      render_async(view)

      assert has_element?(view, "#experiment-status", "draft")
      assert has_element?(view, "tr[data-arm='control']")
      assert has_element?(view, "#read-only")
      refute has_element?(view, "[data-act='start']")
      refute has_element?(view, "#controls")

      render_click(view, "act", %{"act" => "start"})
      assert Engine.get_experiment!(experiment.id, actor: ctx.writer).status == :draft

      {:ok, list, _html} = live(conn, "/agents/experiments")
      assert has_element?(list, "#experiment-#{experiment.id}[data-status='draft']")
      refute has_element?(list, "#define-new")
    end

    @tag subject: "LagrangeAdminWeb.ExperimentLive/a-refused-field-is-marked-under-it"
    test "an experiment defined with no key is marked under its key field", ctx do
      {:ok, list, _html} = live(sign_in(ctx.conn, ctx.writer), "/agents/experiments")
      list |> element("#define-new") |> render_click()

      list
      |> form("#define-form", experiment: %{key: "", hypothesis: "h", reason: "no key"})
      |> render_submit()

      assert LagrangeAdminKit.FieldErrors.under(list, "experiment[key]") != ""
      assert has_element?(list, "#define-error", "Routes must have 1 or more items")
      refute has_element?(list, "#define-error", "Key")
    end

    @tag subject: "LagrangeAdminWeb.ExperimentLive/an-operator-who-configures-agents-defines-arms"

    test "an operator who configures agents defines, arms and starts one, audited", ctx do
      conn = sign_in(ctx.conn, ctx.writer)
      key = "journey-#{System.unique_integer([:positive])}"

      {:ok, list, _html} = live(conn, "/agents/experiments")
      list |> element("#define-new") |> render_click()

      {:error, {:live_redirect, %{to: "/agents/experiments/" <> id}}} =
        list
        |> form("#define-form",
          experiment: %{
            key: key,
            hypothesis: "a tweak needs no planner",
            routes: ["report"],
            allocation_percent: "10",
            min_runs_per_arm: "30",
            reason: "first experiment"
          }
        )
        |> render_submit()

      {:ok, view, _html} = live(conn, "/agents/experiments/#{id}")
      render_async(view)

      for {arm_key, control} <- [{"control", "true"}, {"no-planner", "false"}] do
        view |> element("[data-act='new-arm']") |> render_click()

        view
        |> form("#confirm-form", %{key: arm_key, weight: "1", control: control, reason: "arm"})
        |> render_submit()
      end

      view |> element("[data-act='start']") |> render_click()
      view |> form("#confirm-form", %{reason: "begin"}) |> render_submit()

      assert has_element?(view, "#experiment-status", "running")
      refute has_element?(view, "[data-act='new-arm']")

      assert [%{reason: "begin"}] =
               AuditEvent
               |> Ash.Query.filter(action == "start" and target_id == ^id)
               |> Ash.read!(authorize?: false)
    end
  end

  describe "the run page's route line" do
    @tag subject: "LagrangeAdminWeb.ExperimentLive.Page/names-the-route-who-decided-it-the"
    test "names the route, who decided it, the reason and the arm", ctx do
      {experiment, arms} = draft(ctx.writer)
      [run] = finished_runs(arms["no-planner"], [:completed])

      Ash.Seed.update!(run, %{route_decided_by: :reader, route_reason: :size_change})

      {:ok, view, _html} = live(sign_in(ctx.conn, ctx.writer), "/runs/#{run.id}")
      render_async(view)
      line = view |> element("#run-route") |> render()

      assert line =~ "Route report"
      assert line =~ "decided by the reader"
      assert line =~ "the reader sized it a change"
      assert line =~ "arm no-planner of #{experiment.key}"
    end
  end
end
