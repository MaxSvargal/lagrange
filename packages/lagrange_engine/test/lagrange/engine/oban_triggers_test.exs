defmodule Lagrange.Engine.ObanTriggersTest do
  @moduledoc """
  The triggers on
  `Lagrange.Engine.Gate` and `Lagrange.Engine.Run` introspect with the
  `read_action`/`action`/`state` they declare, and the `:abandoned`
  trigger's `action_input` carries the exact `terminal_cause` that
  distinguishes it from every other cancellation.

  Each trigger was LANDED `scheduler_cron: false`, not `state: :paused` --
  task 1.1 found the latter is Oban Pro-only and raises at boot on this
  umbrella's OSS `oban` (Principle XI: Oban Pro is rejected, not licensed).
  `state` therefore stays at its default `:active`, and `scheduler_cron`
  carried the pause.

  ⚠️ Task 6.1 CUT OVER: the crontab entries for `GateExpiryWorker` and
  `VariantSweepWorker` are gone and these triggers now run themselves, so
  `scheduler_cron` introspects as `AshOban`'s default `"* * * * *"`. The
  assertions below moved with it -- still exact, and now pinning the schedule
  the platform actually runs on rather than the pause it was staged behind. An
  assertion of `false` here after 6.1 would be asserting the cutover did not
  happen.

  This is introspection over `AshOban.Info`, not behaviour. Group 4's contract
  scenarios exercise the triggers actually firing.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- each agents trigger reads its selection, calls its action, every minute

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Gate

  describe "Gate.:expire" do
    @tag subject: "Lagrange.Engine.Gate#expire_trigger"
    test "reads :expired_and_open, calls :expire, scheduled every minute" do
      trigger = AshOban.Info.oban_trigger(Gate, :expire)

      assert trigger.read_action == :expired_and_open
      assert trigger.action == :expire
      assert trigger.state == :active
      assert trigger.scheduler_cron == "* * * * *"
      assert trigger.actor_persister == :none
    end
  end

  describe "Run.:abandoned" do
    @tag subject: "Lagrange.Engine.Run#abandoned_trigger"
    test "reads :abandoned, calls :cancel with the thread-deleted cause, scheduled every minute" do
      trigger = AshOban.Info.oban_trigger(Run, :abandoned)

      assert trigger.read_action == :abandoned
      assert trigger.action == :cancel
      assert trigger.state == :active
      assert trigger.scheduler_cron == "* * * * *"
      assert trigger.actor_persister == :none

      assert trigger.action_input == %{terminal_cause: :cancelled_thread_deleted},
             "the cause is what distinguishes this cancellation from every other one"
    end
  end
end
