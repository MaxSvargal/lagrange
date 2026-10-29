defmodule Lagrange.Engine.Changes.ReleasePostureTest do
  @moduledoc """
  The posture four change modules share: release the thing, log what went wrong,
  and never fail the transition.

  ## Why the posture is tested once and the wiring is tested four times

  `Lagrange.Engine.Changes.ReleaseTenantSlot`, `ReapInvocation`,
  `ReleaseHeldResources` and `ExpireRunWithGate` each used to carry their own
  copy of it, which meant four places to be right and four places to drift. They
  now share `Lagrange.Engine.Changes.Release`, so what is worth asserting is the
  posture itself -- once, against a step that fails in each of the ways a step
  can -- plus the fact that each of the four still reaches it.

  ⚠️ The second half is a BEAM-level check rather than a source grep. It reads
  the `imports` chunk of each compiled module, so a module that stopped calling
  `Release` fails here even if the words are still in its comments, and a module
  that renamed nothing but its alias does not.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: unstated -- a failing release step is logged and never fails the run transition

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Changes.Announce
  alias Lagrange.Engine.Changes.Release
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "release-posture")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "release"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          environment_id: Ash.UUID.generate(),
          instruction: "release posture"
        },
        scope: scope
      )

    %{run: Engine.start_run!(run, %{}, scope: scope)}
  end

  defp complete(run, attach) do
    run
    |> Ash.Changeset.for_update(:complete, %{}, authorize?: false)
    |> attach.()
    |> Ash.update()
  end

  defp committed_state(run) do
    Ash.get!(Run, run.id, authorize?: false).state
  end

  defp failing_step(:raise), do: fn _record -> raise "the released resource blew up" end
  defp failing_step(:exit), do: fn _record -> exit(:released_resource_died) end
  defp failing_step(:error), do: fn _record -> {:error, :released_resource_refused} end

  describe "🔒 a released resource cannot take the transition down with it" do
    # ⚠️ Named rather than captured into a module attribute: a function cannot be
    # escaped into one, and the three ways a step can fail are the whole point of
    # the parameterisation.
    for label <- [:raise, :exit, :error] do
      @tag subject: "Lagrange.Engine.Changes.Release/after-commit-step-#{label}-s"
      test "after_commit: a step that #{label}s still leaves the run completed", ctx do
        assert {:ok, ended} =
                 complete(ctx.run, fn changeset ->
                   Release.after_commit(changeset, failing_step(unquote(label)),
                     describe: &"run #{&1.id} did not release"
                   )
                 end)

        assert ended.state == :completed
        # ⚠️ The point of the whole posture: read back through PostgreSQL rather
        # than trusting the struct the action answered with. An
        # `after_transaction` step runs past the commit, so a raise there used to
        # reach the caller as an exception on a transition that had already
        # happened -- the row said `:completed` and the caller was told the
        # ending failed.
        assert committed_state(ctx.run) == :completed
      end

      @tag subject: "Lagrange.Engine.Changes.Release/after-write-step-#{label}-s"
      test "after_write: a step that #{label}s still commits the transition", ctx do
        assert {:ok, ended} =
                 complete(ctx.run, fn changeset ->
                   Release.after_write(changeset, failing_step(unquote(label)),
                     describe: &"run #{&1.id} did not release"
                   )
                 end)

        assert ended.state == :completed
        # ⚠️ This hook runs INSIDE the transaction, which is
        # `ReleaseTenantSlot`'s reason for using it -- a decrement a rollback
        # must take back belongs there. That is exactly what makes an unrescued
        # raise worse here than above: it would roll the ending back over a
        # counter.
        assert committed_state(ctx.run) == :completed
      end
    end

    @tag subject: "Lagrange.Engine.Changes.Release/rolled-back-transition-releases-nothing"
    test "🔒 a rolled-back transition releases nothing", ctx do
      test_pid = self()

      # `:complete` requires `:running`; a run already completed refuses the
      # second one, and the step must not run for a transition that did not
      # happen.
      {:ok, _ended} = complete(ctx.run, & &1)

      assert {:error, _reason} =
               complete(ctx.run, fn changeset ->
                 Release.after_commit(changeset, fn _record -> send(test_pid, :released) end,
                   describe: &"run #{&1.id} did not release"
                 )
               end)

      refute_received :released
    end
  end

  describe "🔒 every module that shares the posture still reaches it" do
    # The `imports` chunk of a compiled module lists the remote calls it makes,
    # so this is the call itself rather than a mention of it.
    defp calls?(module, target, fun) do
      {:ok, {^module, [imports: imports]}} =
        :beam_lib.chunks(:code.which(module), [:imports])

      Enum.any?(imports, &match?({^target, ^fun, _arity}, &1))
    end

    @tag subject: "Lagrange.Engine.Changes.ExpireRunWithGate/four-release-changes-attach-through"
    test "the four release changes attach through Lagrange.Engine.Changes.Release" do
      for {module, fun} <- [
            {Lagrange.Engine.Changes.ReleaseTenantSlot, :after_write},
            {Lagrange.Engine.Changes.ReapInvocation, :after_commit},
            {Lagrange.Engine.Changes.ReleaseHeldResources, :after_commit},
            {Lagrange.Engine.Changes.ExpireRunWithGate, :after_commit}
          ] do
        assert calls?(module, Release, fun),
               "#{inspect(module)} no longer attaches its release through Release.#{fun}/3"
      end
    end

    @tag subject: "Lagrange.Engine.Changes.Announce/two-announcing-changes-attach-through"
    test "the two announcing changes attach through Lagrange.Engine.Changes.Announce" do
      # `announce/2` was defined verbatim in both of these until 7.1.
      for module <- [
            Lagrange.Engine.Changes.EmitTerminalEvent,
            Lagrange.Engine.Changes.SuspendRun
          ] do
        assert calls?(module, Announce, :after_commit),
               "#{inspect(module)} no longer announces through Announce.after_commit/3"
      end
    end
  end
end
