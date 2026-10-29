defmodule Lagrange.Hosting.Promoted.PublishWithoutTakingTheLiveVersionDown.CutoverOrderTest do
  @moduledoc """
  Promoted out of the archived change publish-without-taking-the-live-version-down.

  The order a deployment touches the serving instance in
  (`sandbox/FR-114/S2`, `sandbox/FR-114/S3`).

  `DeploymentWorker.cutover/1` answers the steps a deployment takes after its
  candidate is built, as data, for an outcome of the smoke check. The worker
  runs exactly these steps, so the order graded here is the order production
  runs.

  ## The wrong implementations this is written against

  The one that shipped. OBSERVED 2026-09-21: the restart tier stopped the
  serving `phx.server` before the new one had booted, so the site was dark
  for the whole publish and stayed dark when it failed.

  One that moves the address before the pin. A crash between the two leaves
  traffic on a build the environment does not record as its own.

  One that stops the previous instance on a failed smoke check "to be clean".
  The previous instance is the only thing serving.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Workers.DeploymentWorker

  describe "a passing smoke check" do
    @tag subject: "Lagrange.Hosting.Workers.DeploymentWorker/pins-then-moves-address-then"
    test "pins, then moves the address, then stops the previous instance" do
      assert DeploymentWorker.cutover(:passed) == [
               :pin,
               :move_serving_address,
               :stop_previous
             ]
    end
  end

  describe "a failing smoke check" do
    @tag subject: "Lagrange.Hosting.Workers.DeploymentWorker/stops-only-candidate"
    test "stops only the candidate" do
      steps = DeploymentWorker.cutover(:failed)

      assert :stop_candidate in steps
      refute :stop_previous in steps
      refute :move_serving_address in steps
    end
  end
end
