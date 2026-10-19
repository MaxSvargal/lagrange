defmodule Axonn.Engine.TerminalCauseTest do
  @moduledoc """
  The closed set of terminal causes, and its totality over the Edge Cases.

  ## What this file asserts that the rest of the suite does not

  A dozen tests already assert one cause each: `Axonn.Build.Roles.PlannerTest`
  that a job naming a role the pipeline cannot run ends `:unexpected_fault`,
  `GatesTest` that a rejection ends `:rejected_at_gate`, `CancellationTest`
  that a deleted thread ends `:cancelled_thread_deleted`. Each is a claim about
  one path.

  ⚠️ That first example used to be *`PipelineTest` that an unimplemented role
  ends `:not_implemented`*, and no test says that any more because no role is
  unimplemented -- see `:not_implemented`'s own description, which records that
  it is now a cause with no live producer and why it stays in the set.

  `SC-012` is not a claim about a path. It says **100%** of failure causes are
  distinguishable rather than generic, *across every failure mode in the Edge
  Cases* -- a claim about the whole set, and one that no number of
  single-cause tests adds up to. Two things can go wrong that they cannot see:

    * a cause is added to the set and nothing ever writes it, so a promise of
      distinguishability is made and silently never kept;
    * an Edge Case is added to `spec.md` and quietly folded into a cause that
      already exists, which is `FR-081`'s failure mode with extra steps.

  So the assertions here are over the *set* and over *`spec.md` itself*: the
  bullets are counted out of the file, every member is driven to an emission,
  and the mapping between them must stay total in both directions.

  ## `FR-081` is about emission, and that is where this checks

  Its wording is *"distinguish failure causes **in what it emits**"*. A cause
  written to the run row and dropped from the terminal event would satisfy every
  assertion on `run.terminal_cause` and fail the requirement, because the thing
  reading it is a Studio view consuming events. Every case below therefore
  asserts the emitted payload, not just the row.

  ## Four Edge Cases have no terminal cause, and must not be given one

  See `@edge_cases`. Forcing them in would mean inventing causes for two things
  that are not failures at all and two whose distinction lives somewhere a
  terminal cause cannot reach -- one of them on a run that has already
  terminated for a different reason. `SC-012` says *every failure mode in the
  Edge Cases*, not every Edge Case; the table records which is which so the
  difference is a decision on record rather than an omission.
  """
  use Axonn.Engine.Test.DataCase, async: true
  import Axonn.Engine.Test.SharedHelpers, only: [reload: 1]

  alias Axonn.Engine
  alias Axonn.Engine.Run
  alias Axonn.Engine.Stage
  alias Axonn.Engine.TerminalCause
  alias Axonn.Engine.Test.Generators

  @spec_path Path.expand("../../../../../docs/legacy/specify/007-agent-runtime/spec.md", __DIR__)
  @external_resource @spec_path

  @instruction "add a health endpoint to the gateway"

  # One row per bullet in `spec.md` § *Edge Cases*, in the order they appear.
  #
  # `cause:` -- the run ends, and this member of the closed set says why.
  # `elsewhere:` -- the run does not end here, or ends for an unrelated reason,
  # and this names where the distinction actually lives. A row must have exactly
  # one of the two.
  @edge_cases [
    %{
      gist: "the tenant leaves `active` mid-run",
      cause: :cancelled_tenant_inactive
    },
    %{
      gist: "two cancellations arrive for one run",
      elsewhere:
        "`Axonn.Engine.Cancellation.cancel/3` returns `{:ok, run}` for the " <>
          "second, carrying the cause the first wrote. The edge case asks for " <>
          "idempotence, and a distinct cause here would mean the second " <>
          "cancellation changed something -- the opposite of what it promises."
    },
    %{
      gist: "teardown itself partially fails",
      elsewhere:
        "`{:partial_release, _}` from `Axonn.Engine.Teardown`, and the run's " <>
          "`released_at` staying `nil` for `Axonn.Engine.Workers.RunReconcileWorker` " <>
          "to find. The run already ended for its own reason; overwriting that " <>
          "with a teardown failure would lose why it ended."
    },
    %{
      gist: "a run resumes on a different platform instance",
      elsewhere: "not a failure. Durable state, asserted in `Axonn.Engine.ResumeTest`."
    },
    %{
      gist: "the sandbox a run is attached to is destroyed mid-run",
      cause: :sandbox_lost
    },
    %{
      gist: "two runs target one project's single slot",
      cause: :environment_conflict
    },
    %{
      gist: "a gate is decided for a run that already terminated",
      elsewhere:
        "the decision is refused by `Axonn.Engine.Gates`, and the run keeps " <>
          "the cause that terminated it. The distinction belongs to the " <>
          "decision, not to the run -- a run cannot be given a second ending."
    },
    %{
      gist: "the self-check passed but execution contradicted the plan",
      cause: :execution_failed
    },
    %{
      gist: "a Studio view connects to a run already in progress",
      elsewhere: "not a failure. Replay-then-live, asserted in `Axonn.Engine.DurableEventsTest`."
    },
    %{
      gist: "the thread is deleted before the run completes",
      cause: :cancelled_thread_deleted
    }
  ]

  @moduletag given: [:tenant, :scope]
  setup %{tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "terminal-cause-test")

    %{project: project}
  end

  describe "🔒 the set is closed (T070, FR-081)" do
    @tag subject: "Axonn.Engine/cause-outside-set-refused-not"
    test "a cause outside the set is refused, not stored", ctx do
      run = running(ctx)

      assert {:error, error} =
               Engine.fail_run(run, :something_went_wrong, %{}, scope: ctx.scope)

      assert %Ash.Error.Invalid{} = error

      # ⚠️ And the row is untouched. A constraint that refused the write but
      # left the run terminated would be worse than none: the run would be over
      # with no cause at all, which is the generic error `FR-081` rules out
      # wearing a different disguise.
      assert reload(run).state == :running
      assert reload(run).terminal_cause == nil
    end

    @tag subject: "Axonn.Engine/ok-refused-failure-cause"
    test "`:ok` is refused as a *failure* cause", ctx do
      run = running(ctx)

      assert {:error, %Ash.Error.Invalid{}} = Engine.fail_run(run, :ok, %{}, scope: ctx.scope)
    end

    @tag subject: "Axonn.Engine/cancel-takes-three-cancellations-nothing"
    test "`:cancel` takes the three cancellations and nothing else", ctx do
      run = running(ctx)

      # A cancellation is not a way to record an arbitrary ending. `:cancel`'s
      # set is narrower than `:fail`'s on purpose, and this is what keeps a
      # caller from routing a failure through it to skip `failed_stage`.
      assert {:error, %Ash.Error.Invalid{}} =
               Engine.cancel_run(run, :execution_failed, %{}, scope: ctx.scope)

      assert {:error, %Ash.Error.Invalid{}} =
               Engine.cancel_run(run, :gate_expired, %{}, scope: ctx.scope)
    end

    @tag subject: "Axonn.Engine.Run/stage-s-outcome-run-s"
    test "a stage's outcome and a run's cause are one list, not two" do
      # ⚠️ Asserted as identity rather than by restating the members. Two lists
      # that happen to agree today are the drift `FR-081` cares about: a stage
      # finishing `:execution_failed` and a run ending `:execution_error` are
      # the same event described twice, and no test comparing each to its own
      # literal would notice.
      #
      # ⚠️ Both attributes name the same *type module*, so the two cannot be
      # equal-today-different-tomorrow: there is one list and both name it.
      stage_outcome = Ash.Resource.Info.attribute(Stage, :outcome)
      run_cause = Ash.Resource.Info.attribute(Run, :terminal_cause)

      assert stage_outcome.type == Axonn.Engine.TerminalCause
      assert run_cause.type == stage_outcome.type
      assert Axonn.Engine.TerminalCause.values() == Axonn.Engine.TerminalCause.values()
    end
  end

  describe "🔒 every cause reaches what is emitted (T070, FR-081, SC-012)" do
    # The generic-error failure mode is not "the cause is wrong" -- it is the
    # cause being absent from the thing a reader reads. `EmitTerminalEvent`
    # copies it into the payload, and nothing else asserts that copy happens for
    # more than one member.
    for cause <- Axonn.Engine.TerminalCause.values() do
      @cause cause

      @tag subject: "Axonn.Engine/#{cause}-written-emitted"
      test "#{cause} is written and emitted", ctx do
        run = terminate(ctx, @cause)

        assert run.state in Run.terminal_states()
        assert run.terminal_cause == @cause

        assert [event] = ctx |> events(run) |> Enum.filter(&(&1.kind == :terminal))

        assert event.payload["terminal_cause"] == to_string(@cause),
               "#{@cause} reached the run row but not the terminal event, so a " <>
                 "reader consuming events cannot distinguish it"

        assert event.payload["state"] == to_string(run.state)
      end
    end

    @tag subject: "Axonn.Engine/causes-emitted-cover-whole-set"
    test "the causes emitted cover the whole set, and collapse nowhere", ctx do
      emitted =
        for cause <- Axonn.Engine.TerminalCause.values(), into: %{} do
          run = terminate(ctx, cause)
          [event] = ctx |> events(run) |> Enum.filter(&(&1.kind == :terminal))
          {cause, event.payload["terminal_cause"]}
        end

      # Totality in both directions: nothing in the set went unemitted, and no
      # two members arrived at a reader as the same string.
      assert Map.keys(emitted) |> Enum.sort() == Enum.sort(Axonn.Engine.TerminalCause.values())

      assert emitted |> Map.values() |> Enum.uniq() |> length() ==
               length(Axonn.Engine.TerminalCause.values()),
             "two causes emit the same value, which is the collapse FR-081 forbids"

      refute Enum.any?(Map.values(emitted), &is_nil/1)
    end
  end

  describe "🔒 the Edge Cases are covered, and stay covered (T070, SC-012)" do
    @tag subject: "agents-runs/terminal-cause/there-row-every-bullet-spec"
    test "there is a row for every bullet in spec.md" do
      # ⚠️ Counted out of the file rather than restated. The failure this
      # catches is an Edge Case being *added* -- a new failure mode arriving
      # with no cause of its own and no decision recorded that it does not need
      # one. Restating the count here would agree with itself forever.
      bullets =
        @spec_path
        |> File.read!()
        |> String.split("### Edge Cases", parts: 2)
        |> List.last()
        |> String.split("\n## ", parts: 2)
        |> List.first()
        |> String.split("\n")
        |> Enum.count(&String.starts_with?(&1, "- "))

      assert bullets == length(@edge_cases),
             "spec.md has #{bullets} Edge Cases and this file classifies " <>
               "#{length(@edge_cases)}. A new one needs a cause of its own, or " <>
               "a recorded reason it does not end a run."
    end

    @tag subject: "agents-runs/terminal-cause/each-row-names-cause-names"
    test "each row names a cause or names where the distinction lives, never both" do
      for row <- @edge_cases do
        assert Map.has_key?(row, :cause) != Map.has_key?(row, :elsewhere),
               "#{row.gist}: exactly one of :cause / :elsewhere"
      end
    end

    @tag subject: "Axonn.Engine.TerminalCause/every-cause-named-member-closed"
    test "every cause named is a member of the closed set" do
      for %{cause: cause, gist: gist} <- run_ending() do
        assert cause in Axonn.Engine.TerminalCause.values(),
               "#{gist} names #{cause}, which is not in the set"
      end
    end

    @tag subject: "agents-runs/terminal-cause/no-two-run-ending-edge"
    test "no two run-ending Edge Cases share a cause" do
      causes = Enum.map(run_ending(), & &1.cause)

      assert causes == Enum.uniq(causes),
             "two Edge Cases collapse into one cause, which is SC-012's failure exactly"
    end

    # ⚠️ The converse is deliberately **not** asserted, and MEASURED: nine of
    # the fourteen causes have no Edge Case, which is correct and not a gap.
    #
    # `spec.md` puts its ordinary endings in the User Stories and reserves the
    # Edge Cases for what happens at the margins, so `:ok` (Story 1),
    # `:cancelled_by_user` (Story 5), `:gate_expired` and `:rejected_at_gate`
    # (Story 4) are all named by requirements and none of them is an Edge Case.
    # `:self_check_failed`, `:verification_exhausted`, `:not_implemented` and
    # `:unexpected_fault` come from `FR-022`, `FR-030`, `FR-032` and the
    # driver's own defects.
    #
    # `:timeout` is the one that changed hands. T070 measured that nothing wrote
    # it and guarded the gap with a test in this file; `fix-stage-dispatch-and-
    # terminal-honesty` gave it a requirement -- the stage dispatch bound -- and
    # `Axonn.Engine.Workers.StageWorker` now writes it when that bound expires. It
    # stays surplus here because that requirement lives in
    # `openspec/specs/agents-roles/spec.md`, not in 007's Edge Cases.
    #
    # Requiring a bijection would force either a fake Edge Case or the deletion
    # of a cause a real path writes. What is asserted instead is that the
    # surplus is exactly this list -- so a cause added with no home in either
    # place is a failure here.
    @tag subject: "Axonn.Engine.TerminalCause/set-superset-every-one-surplus"
    test "the set is a superset, and every one of the surplus is accounted for" do
      surplus = Axonn.Engine.TerminalCause.values() -- Enum.map(run_ending(), & &1.cause)

      assert Enum.sort(surplus) == [
               # Its home is this change's `agents` requirement -- *a worker
               # that gives up on a run records the ending before it stops* --
               # and specifically its second half, that exhausting attempts is
               # its own ending. 007 had one way of giving up; this is the
               # other, and collapsing it into `:unexpected_fault` would tell a
               # person the platform refused a run it actually retried three
               # times.
               :attempts_exhausted,
               :cancelled_by_user,
               # A child flow stopped with its parent (`agents/FR-468`).
               :cancelled_with_parent,
               # Its home is `openspec/specs/agents-runs/spec.md`'s `FR-091`, not a
               # 007 Edge Case: 007 had no notion of a stage that ran out of
               # harness room and was handed more of it. Each continuation was
               # the same attempt against the same session, so collapsing this
               # into `:attempts_exhausted` would claim three failed tries
               # where there was one long one, and collapsing it into
               # `:stage_ceiling` or `:timeout` would claim a clock expired
               # when what ran out was a count.
               :continuations_exhausted,
               :escalated,
               :gate_expired,
               :not_implemented,
               :ok,
               # Its home is `openspec/specs/agents-runs/spec.md`'s `FR-095`, not a
               # 007 Edge Case: 007 had no notion of a person pausing a stage
               # and speaking to it again. It is deliberately not
               # `:continuations_exhausted` even though both spend the same
               # allowance from the same counter -- the requirement is that the
               # record say WHO spent it, and a person who kept steering a run
               # is not a role looping on nothing.
               :pauses_exhausted,
               # A tool stage's own endings (`agents/FR-415/S3`, `S4`).
               :product_missing,
               :recording_missing,
               :rejected_at_gate,
               :rerouted,
               :self_check_failed,
               # Its home is `openspec/specs/agents-runs/spec.md`'s `FR-090`, not a
               # 007 Edge Case: 007 had no notion of a stage that is working
               # and simply runs out of allowance. It is surplus for the same
               # reason `:timeout` is, and it exists because `:timeout` was
               # answering for both -- a coder streaming continuously for
               # eleven minutes was recorded as having stopped answering.
               :stage_ceiling,
               # Its home is this change's `agents` requirement — *a run the
               # platform ended because nothing was left to advance it* — not a
               # 007 Edge Case. 007 described runs that end because something
               # went wrong or somebody said stop; a run whose gate, stage and
               # sandbox all went away while it stayed non-terminal is neither,
               # and had no cause at all until this one.
               :stranded,
               :timeout,
               :tool_failed,
               :unexpected_fault,
               :verification_exhausted
             ]
    end
  end

  # ⚠️ A guard test stood here and is deliberately GONE, not moved.
  #
  # It asserted that nothing in the run runtime writes `:timeout`, and it was
  # right when it was written: `FR-081` put the cause in the closed set, 007 had
  # no run-duration requirement, and so a promise of distinguishability was
  # being made that nothing could keep. Its own comment named the fix -- *"it
  # fails when something starts writing `:timeout`, and the fix is to delete it
  # and add the Edge Case."*
  #
  # `fix-stage-dispatch-and-terminal-honesty` is that requirement arriving.
  # `openspec/specs/agents-roles/spec.md` § *One number bounds a stage, and the driver
  # owns it* states the limit and the outcome -- *"the run's terminal cause says
  # the deadline expired"* -- and `Axonn.Engine.Workers.StageWorker` writes
  # `:timeout` when the dispatch bound expires, with the bound in the detail.
  # `Axonn.Engine.StageDispatchTest` is where that is asserted.
  #
  # The home is that requirement rather than a new 007 Edge Case bullet: the
  # limit is a property of dispatching a stage, which 007 does not describe, and
  # backdating a bullet into a spec that never had the requirement would make
  # the record say 007 anticipated this. It did not, T070 measured that it did
  # not, and that measurement is worth keeping legible.

  # The two causes a stranded run
  # would otherwise have been filed under, asserted apart rather than assumed
  # apart: the whole reason for a new member is that neither of these says the
  # right thing to the person reading it.
  describe "🔒 a swept run's cause is its own (agents: nothing was left to advance it)" do
    @tag subject: "Axonn.Engine.TerminalCause/stranded-member-neither-timeout-nor"
    test "🔒 :stranded is a member, and is neither :timeout nor :unexpected_fault" do
      assert :stranded in Axonn.Engine.TerminalCause.values()

      refute :stranded == :timeout
      refute :stranded == :unexpected_fault
    end

    @tag subject: "Axonn.Engine/says-something-neither-those-says"
    test "🔒 and it says something neither of those says", ctx do
      sentences =
        Map.new([:stranded, :timeout, :unexpected_fault], fn cause ->
          {cause, TerminalCause.description(cause)}
        end)

      assert Enum.uniq(Map.values(sentences)) == Map.values(sentences),
             """
             A cause a person cannot tell apart from another in words is a
             cause that collapsed, whatever the atom says:

               #{inspect(sentences)}
             """

      # A description that is missing or blank would make the uniqueness above
      # hold for the wrong reason.
      for {cause, sentence} <- sentences do
        assert is_binary(sentence) and String.trim(sentence) != "",
               "#{cause} has no sentence"
      end

      # It is writable, not merely declared. A member no action accepts is a
      # vocabulary entry with no ending behind it.
      assert {:ok, run} =
               Engine.fail_run(running(ctx), :stranded, %{failed_stage: :shout},
                 scope: ctx.scope
               )

      assert run.terminal_cause == :stranded
    end
  end

  # `agents/FR-090`. The two bounds a stage is held to end it under two causes,
  # and this is the file that says they did not collapse back into one.
  describe "🔒 silence and the ceiling are two endings (agents/FR-090)" do
    @tag subject: "Axonn.Engine.Stage/stage-ceiling-member-not-timeout"
    test "🔒 :stage_ceiling is a member, and is not :timeout" do
      causes = Axonn.Engine.TerminalCause.values()

      # Both members, and two of them -- the whole content of the change is
      # that one bound stopped answering for two facts.
      assert :stage_ceiling in causes
      assert :timeout in causes

      # The two consumers still read one vocabulary. A stage outcome typed
      # against a second enum is the drift this module exists to prevent, and
      # it would show up here as a cause the run can end with and the stage
      # cannot.
      outcome = Ash.Resource.Info.attribute(Axonn.Engine.Stage, :outcome)
      assert outcome.type == TerminalCause
      assert :stage_ceiling in TerminalCause.values()
    end

    @tag subject: "Axonn.Engine.TerminalCause/words-send-reader-two-different"
    test "🔒 and the words send a reader to two different places" do
      ceiling = TerminalCause.description(:stage_ceiling)
      silence = TerminalCause.description(:timeout)

      refute ceiling == silence

      # And the actual content of the distinction: one names the setting to
      # raise, the other names the invocation that went quiet.
      assert ceiling =~ "stage_ceiling_ms"
      assert silence =~ "no_output_deadline_ms"
      assert silence =~ "silent"
    end

    @tag subject: "Axonn.Engine/both-writable-through-same-action"
    test "🔒 both are writable, through the same action", ctx do
      for cause <- [:timeout, :stage_ceiling] do
        assert {:ok, run} =
                 Engine.fail_run(running(ctx), cause, %{failed_stage: :say}, scope: ctx.scope)

        assert run.terminal_cause == cause
      end
    end
  end

  describe "the harness account is optional" do
    # The argument exists so an ending driven by the CLI can carry what the
    # harness said about it. Every other ending -- a gate, a timeout, a
    # cancellation -- has no harness account to give, and those callers pass
    # nothing at all. Both actions must keep working for them, which is what
    # these two assert: the argument is additive, not a new requirement on
    # every terminal path.
    @tag subject: "Axonn.Engine/complete-takes-no-harness-explicit"
    test "complete takes no harness, or an explicit nil", ctx do
      assert %Run{terminal_cause: :ok} =
               ctx |> running() |> Engine.complete_run!(%{}, scope: ctx.scope)

      assert %Run{terminal_cause: :ok} =
               ctx |> running() |> Engine.complete_run!(%{harness: nil}, scope: ctx.scope)
    end

    @tag subject: "Axonn.Engine/fail-takes-no-harness-explicit"
    test "fail takes no harness, or an explicit nil", ctx do
      assert %Run{terminal_cause: :execution_failed} =
               ctx
               |> running()
               |> Engine.fail_run!(:execution_failed, %{failed_stage: :shout}, scope: ctx.scope)

      assert %Run{terminal_cause: :execution_failed} =
               ctx
               |> running()
               |> Engine.fail_run!(
                 :execution_failed,
                 %{failed_stage: :shout, harness: nil},
                 scope: ctx.scope
               )
    end
  end

  # --- helpers ---------------------------------------------------------------

  defp run_ending, do: Enum.filter(@edge_cases, &Map.has_key?(&1, :cause))

  # Drives a run to the ending `cause` names, through the action that owns it --
  # `:complete` for `:ok`, `:expire` for `:gate_expired`, `:cancel` for the
  # three cancellations, `:fail` for the rest. Routing them all through `:fail`
  # would assert the attribute constraint and nothing about which action can
  # write which cause.
  defp terminate(ctx, :ok) do
    ctx |> running() |> Engine.complete_run!(%{}, scope: ctx.scope)
  end

  defp terminate(ctx, :gate_expired) do
    ctx
    |> running()
    |> Engine.park_run!(%{}, scope: ctx.scope)
    |> Engine.expire_run!(%{}, scope: ctx.scope)
  end

  defp terminate(ctx, cause)
       when cause in [
              :cancelled_by_user,
              :cancelled_tenant_inactive,
              :cancelled_thread_deleted,
              :cancelled_with_parent
            ] do
    ctx |> running() |> Engine.cancel_run!(cause, %{}, scope: ctx.scope)
  end

  defp terminate(ctx, cause) do
    ctx |> running() |> Engine.fail_run!(cause, %{failed_stage: :shout}, scope: ctx.scope)
  end

  defp running(ctx) do
    ctx
    |> admitted()
    |> Engine.start_run!(%{current_stage: :shout}, scope: ctx.scope)
  end

  defp admitted(ctx) do
    thread =
      Engine.open_thread!(
        ctx.tenant.id,
        ctx.project.id,
        %{title: "terminal-cause-#{System.unique_integer([:positive])}"},
        scope: ctx.scope
      )

    Engine.admit_run!(
      %{
        tenant_id: ctx.tenant.id,
        thread_id: thread.id,
        project_id: ctx.project.id,
        starting_stage: :shout,
        instruction: @instruction,
        scope_snapshot: %{"tenant_id" => ctx.tenant.id}
      },
      scope: ctx.scope
    )
  end

  defp events(ctx, run), do: Engine.list_events_for_run!(run.id, scope: ctx.scope)
end
