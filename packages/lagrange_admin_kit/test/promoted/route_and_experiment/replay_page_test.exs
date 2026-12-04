defmodule Lagrange.Promoted.RouteAndExperiment.ReplayPageTest do
  @moduledoc """
  Promoted out of the archived change route-and-experiment.

  `admin-console/FR-031`: a replay shows its estimate first and starts only
  once an operator who configures agents confirms it; its preferences total
  per arm, and any operator records one; the performance page, split by
  route, counts each route's runs by who decided them.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Evals.Replays.ReplayWorker
  alias Lagrange.Metering.ConsumptionRecord
  alias Lagrange.Operators.AuditEvent
  alias Lagrange.Platform.TestSupport.Generators

  setup %{conn: conn} do
    writer = Lagrange.Operators.grant_agent_configuration!(enrolled_operator(), authorize?: false)
    %{conn: conn, writer: writer}
  end

  defp experiment(operator) do
    experiment =
      Engine.define_experiment!(
        %{
          key: "planner-#{System.unique_integer([:positive])}",
          hypothesis: "the planner is not needed for a brief",
          routes: [:echo],
          allocation_percent: 0,
          reason: "contract"
        },
        actor: operator
      )

    for {key, control?} <- [{"control", true}, {"no-planner", false}] do
      Engine.add_experiment_arm!(
        %{experiment_id: experiment.id, key: key, control?: control?, reason: "contract"},
        actor: operator
      )
    end

    experiment
  end

  defp golden_set(operator, count) do
    Engine.publish_golden_set!(
      %{
        name: "briefs-#{System.unique_integer([:positive])}",
        items:
          for(n <- 1..count, do: %{key: "item-#{n}", instruction: "shop #{n}", route: "echo"}),
        note: "contract"
      },
      actor: operator
    )
  end

  # Live, finished runs on `route`, each costing `usd`.
  defp costed_runs(route, usd, count, decided_by \\ :rule) do
    {tenant, scope} = Generators.Tenancy.tenant_with_scope()

    for n <- 1..count do
      project =
        Lagrange.Engine.Test.Generators.project(
          owner_ref: tenant.id,
          name: "costed-#{route}-#{n}"
        )

      thread = Engine.open_thread!(tenant.id, project.id, %{title: "costed"}, scope: scope)

      run =
        Engine.admit_run!(
          %{
            tenant_id: tenant.id,
            thread_id: thread.id,
            project_id: project.id,
            route: route,
            instruction: "a shop",
            environment_id: Ash.UUID.generate()
          },
          scope: scope
        )

      run = Ash.Seed.update!(run, %{state: :completed, route_decided_by: decided_by})

      Ash.Seed.seed!(ConsumptionRecord, %{
        source: "contract",
        source_event_id: "evt-#{System.unique_integer([:positive])}",
        key_origin: :platform_synthesized,
        tenant_ref: tenant.id,
        run_ref: run.id,
        unit: :input_tokens,
        quantity: Decimal.new(1000),
        amount: Decimal.from_float(usd),
        currency: "USD",
        backend_kind: :direct_api,
        funding_source: :platform_supplied,
        measurement: :platform_observed,
        occurred_at: DateTime.utc_now()
      })

      run
    end
  end

  describe "admin-console/FR-031/S1" do
    @tag subject: "LagrangeAdminWeb.ReplayLive/a-refused-field-is-marked-under-it"
    test "a golden set with no name is marked under its name field", ctx do
      {:ok, view, _html} = live(sign_in(ctx.conn, ctx.writer), "/agents/replays")
      view |> element("#new-golden-set") |> render_click()

      view
      |> form("#golden-form", golden_set: %{name: "", items: "[]", note: "no name"})
      |> render_submit()

      assert LagrangeAdminKit.FieldErrors.under(view, "golden_set[name]") != ""
      refute has_element?(view, "#golden-error")
    end

    @tag subject: "LagrangeAdminWeb.ReplayLive/a-replay-of-12-items-shows-19"
    test "a replay of 12 items shows $19.20 for 24 runs, and starts only once confirmed", ctx do
      costed_runs(:echo, 0.80, 3)
      experiment = experiment(ctx.writer)
      set = golden_set(ctx.writer, 12)
      conn = sign_in(ctx.conn, ctx.writer)

      {:ok, list, _html} = live(conn, "/agents/replays")
      list |> element("#new-replay") |> render_click()

      {:error, {:live_redirect, %{to: "/agents/replays/" <> id}}} =
        list
        |> form("#prepare-form",
          replay: %{experiment_id: experiment.id, golden_set_id: set.id, reason: "planner"}
        )
        |> render_submit()

      {:ok, view, _html} = live(conn, "/agents/replays/#{id}")

      assert view |> element("[data-figure='estimate']") |> render() =~ "$19.20 for 24 runs"
      assert has_element?(view, "#not-started")
      assert has_element?(view, "#replay-status[data-status='prepared']")
      refute_enqueued(worker: ReplayWorker)

      view |> element("#start") |> render_click()
      view |> form("#confirm-form", %{reason: "estimate read"}) |> render_submit()

      assert has_element?(view, "#replay-status[data-status='running']")
      assert_enqueued(worker: ReplayWorker, args: %{"replay_id" => id})

      assert [%{reason: "estimate read"}] =
               AuditEvent
               |> Ash.Query.filter(action == "start" and target_id == ^id)
               |> Ash.read!(authorize?: false)

      page = "/agents/replays/#{id}"

      assert [_read] =
               AuditEvent
               |> Ash.Query.filter(target_id == ^page)
               |> Ash.read!(authorize?: false)
    end

    @tag subject: "LagrangeAdminWeb.ReplayLive.Page/a-read-only-operator-sees-the-estimate"
    test "a read-only operator sees the estimate and no control to start it", ctx do
      replay =
        Engine.prepare_replay!(
          %{
            experiment_id: experiment(ctx.writer).id,
            golden_set_id: golden_set(ctx.writer, 2).id,
            reason: "planner"
          },
          actor: ctx.writer
        )

      {:ok, view, _html} =
        live(sign_in(ctx.conn, enrolled_operator()), "/agents/replays/#{replay.id}")

      assert has_element?(view, "[data-figure='estimate']")
      refute has_element?(view, "#start")

      render_click(view, "start", %{})
      render_click(view, "confirm", %{"reason" => "crafted"})

      assert Engine.get_replay!(replay.id, actor: ctx.writer).status == :prepared
      refute_enqueued(worker: ReplayWorker)
    end
  end

  describe "admin-console/FR-031/S2" do
    @tag subject: "LagrangeAdminWeb.ReplayLive.Page/7-b-3-a-and-2-same"
    test "7 b, 3 a and 2 same read as arm b preferred 7 to 3, with 2 the same", ctx do
      replay =
        Engine.prepare_replay!(
          %{
            experiment_id: experiment(ctx.writer).id,
            golden_set_id: golden_set(ctx.writer, 12).id,
            reason: "planner"
          },
          actor: ctx.writer
        )

      choices = List.duplicate(:b, 7) ++ List.duplicate(:a, 3) ++ [:same, :same]

      pairs =
        for n <- 1..12 do
          Engine.open_replay_pair!(%{replay_id: replay.id, item_key: "item-#{n}"},
            authorize?: false
          )
        end

      [{last, :same} | earlier] = Enum.reverse(Enum.zip(pairs, choices))

      for {pair, choice} <- earlier do
        Engine.prefer_replay_pair!(pair, %{preference: choice}, actor: ctx.writer)
      end

      {:ok, view, _html} =
        live(sign_in(ctx.conn, enrolled_operator()), "/agents/replays/#{replay.id}")

      view
      |> element("tr[data-item='#{last.item_key}'] [data-prefer='same']")
      |> render_click()

      assert has_element?(view, "tr[data-item='#{last.item_key}'][data-preference='same']")

      assert view |> element("#preference-totals") |> render() =~
               "Arm b (no-planner) preferred 7 to 3, with 2 the same."
    end
  end

  describe "the performance page by route" do
    @tag subject: "LagrangeAdminWeb.ReplayLive.Page/each-route-counts-its-runs-and-who"
    test "each route counts its runs and who decided them", ctx do
      costed_runs(:echo, 0.5, 2, :reader)
      costed_runs(:echo, 0.5, 1, :person)

      {:ok, view, _html} = live(sign_in(ctx.conn, ctx.writer), "/performance?split=route")
      render_async(view, Lagrange.Engine.Performance.timeout())

      row = "#run-figures tr[data-group='echo']"
      assert view |> element("#{row} [data-figure='runs']") |> render() =~ "3"

      assert view |> element("#{row} [data-figure='deciders']") |> render() =~
               "person 1, reader 2"
    end
  end
end
