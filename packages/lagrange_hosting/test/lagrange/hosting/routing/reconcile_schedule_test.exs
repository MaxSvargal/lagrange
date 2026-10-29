defmodule Lagrange.Hosting.Routing.ReconcileScheduleTest do
  @moduledoc """
  The edge reconciler schedules on its configured interval, and a source it
  cannot read ends the pass rather than emptying the edge.
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  alias Lagrange.Hosting.Routing.CaddyReconciler

  defmodule UnreadableSource do
    @moduledoc false

    # How a source that queries the control plane fails: `routes/0` returns a
    # list by contract, so a failed read arrives as a raise, not as a value.
    def routes, do: raise(RuntimeError, "connection not available")
  end

  describe "the reconcile interval" do
    # ⚠️ `Lagrange.Hosting.Extension.children/1` starts this process with no
    # options, so configuration is the only seam production takes; absence and
    # presence are both asserted here, not only the `opts` override.
    setup do
      previous = Lagrange.Config.get_env(:lagrange_hosting, CaddyReconciler)

      %{previous: previous}
    end

    defp start_reconciler(name) do
      # `source: nil` so starting it reconciles nothing: this is a test about
      # the schedule, and a real source would reach the control plane's database
      # and a proxy admin socket at `{:continue, :reconcile}`.
      start_supervised!({CaddyReconciler, name: name, source: nil})
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/configured-interval-process-schedules"
    test "a configured interval is the one the process schedules on", %{previous: previous} do
      with_config(:lagrange_hosting, [
        {CaddyReconciler, Keyword.put(previous || [], :interval, :timer.seconds(30))}
      ])

      assert :sys.get_state(start_reconciler(:reconciler_configured_interval)).interval ==
               :timer.seconds(30),
             """
             The configured interval was ignored, so development cannot ask for
             a short one: a sandbox that starts is then unreachable for up to
             five minutes while the platform reports it running.
             """
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/absence-means-five-minutes-unchanged"
    test "absence means five minutes, unchanged", %{previous: previous} do
      with_config(:lagrange_hosting, [
        {CaddyReconciler, Keyword.delete(previous || [], :interval)}
      ])

      assert :sys.get_state(start_reconciler(:reconciler_default_interval)).interval ==
               :timer.minutes(5),
             """
             The default moved. Adding a configuration key must not change the
             behaviour of any environment that does not set it -- production
             sets no interval and must keep the five minutes it has always had.
             """
    end

    @tag subject:
           "Lagrange.Hosting.Routing.CaddyReconciler/explicit-option-still-wins-over-configuration"
    test "an explicit option still wins over configuration", %{previous: previous} do
      with_config(:lagrange_hosting, [
        {CaddyReconciler, Keyword.put(previous || [], :interval, :timer.seconds(30))}
      ])

      {:ok, pid} =
        CaddyReconciler.start_link(
          name: :reconciler_explicit_interval,
          source: nil,
          interval: :timer.hours(1)
        )

      assert :sys.get_state(pid).interval == :timer.hours(1),
             "configuration overrode an interval the caller passed explicitly"

      GenServer.stop(pid)
    end
  end

  describe "🔒 a route source that cannot be read" do
    @tag subject:
           "Lagrange.Hosting.Routing.CaddyReconciler/ends-pass-failure-rather-than-converging-nothing"
    test "ends the pass in failure rather than converging on nothing" do
      {:ok, pid} =
        CaddyReconciler.start_link(
          name: :reconciler_unreadable,
          source: UnreadableSource,
          interval: :timer.hours(1)
        )

      assert {:error, {:route_source_failed, UnreadableSource, _detail}} =
               CaddyReconciler.reconcile(pid),
             """
             A read that failed was reported as a successful pass. Nothing
             downstream can then tell "the edge is converged" from "the edge
             was never read", which is the whole of `routing/FR-003`.
             """

      GenServer.stop(pid)
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/removes-route-pass-does-crash-loop"
    test "removes no route in that pass, and does not crash-loop" do
      # The client is the only thing that can remove a route, and it is never
      # reached: this admin socket does not exist, so any call through it would
      # fail loudly rather than returning the source's own error.
      {:ok, pid} =
        CaddyReconciler.start_link(
          name: :reconciler_unreadable_no_removal,
          source: UnreadableSource,
          interval: :timer.hours(1),
          client_opts: [admin_socket: "/nonexistent/admin.sock"]
        )

      ref = Process.monitor(pid)

      assert {:error, {:route_source_failed, _, _}} = CaddyReconciler.reconcile(pid)

      # A crash here restarts the process, which reconciles again -- a crash
      # loop against whatever made the source unreadable in the first place.
      refute_received {:DOWN, ^ref, :process, ^pid, _reason}

      GenServer.stop(pid)
    end
  end
end
