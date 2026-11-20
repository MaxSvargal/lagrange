defmodule Lagrange.Hosting.Routing.CaddyReconcilerConfirmTest do
  @moduledoc """
  `CaddyReconciler.confirm/2` answers every router a publish can meet, and
  never exits (`sandbox/FR-239`).

  The stand-ins are the ones the contract grader uses: a router that never
  answers, one that answers with an error, one that is absent, plus one that
  confirms.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Routing.CaddyReconciler

  defmodule Router do
    @moduledoc false
    use GenServer

    def start_link({name, mode}), do: GenServer.start_link(__MODULE__, mode, name: name)

    @impl true
    def init(mode), do: {:ok, mode}

    @impl true
    def handle_call(:reconcile, _from, :silent), do: {:noreply, :silent}

    def handle_call(:reconcile, _from, :failing),
      do: {:reply, {:error, :admin_api_down}, :failing}

    def handle_call(:reconcile, _from, :confirming), do: {:reply, {:ok, 3}, :confirming}

    def handle_call(:reconcile, from, :slow) do
      Process.send_after(self(), {:answer, from}, 1_000)
      {:noreply, :slow}
    end

    @impl true
    def handle_info({:answer, from}, mode) do
      GenServer.reply(from, {:ok, 3})
      {:noreply, mode}
    end
  end

  defp router(mode) do
    name = :"confirm_router_#{System.unique_integer([:positive])}"
    start_supervised!({Router, {name, mode}})
    name
  end

  @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/pass-ran-ok"
  test "a pass that ran is :ok" do
    assert CaddyReconciler.confirm(router(:confirming)) == :ok
  end

  @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/pass-failed-unconfirmed-reason"
  test "a pass that failed is unconfirmed, with its reason" do
    assert CaddyReconciler.confirm(router(:failing)) == {:unconfirmed, :admin_api_down}
  end

  @tag subject:
         "Lagrange.Hosting.Routing.CaddyReconciler/router-never-answers-unconfirmed-within-bound-exit"
  test "a router that never answers is unconfirmed within the bound, not an exit" do
    assert CaddyReconciler.confirm(router(:silent), 200) == {:unconfirmed, :timeout}
  end

  @tag subject:
         "Lagrange.Hosting.Routing.CaddyReconciler/router-never-answers-unconfirmed-within-bound-exit"
  test "the bound is the caller's: a router answering a second after the call misses 200 ms and meets 5 s" do
    name = router(:slow)

    assert CaddyReconciler.confirm(name, 200) == {:unconfirmed, :timeout}
    assert CaddyReconciler.confirm(name, 5_000) == :ok
  end

  @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/router-host-router"
  test "no router on this host is :no_router" do
    absent = :"confirm_router_absent_#{System.unique_integer([:positive])}"
    assert CaddyReconciler.confirm(absent) == :no_router
  end
end
