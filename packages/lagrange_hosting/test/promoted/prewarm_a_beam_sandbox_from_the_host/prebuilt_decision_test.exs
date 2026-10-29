defmodule Lagrange.Hosting.Promoted.PrewarmABeamSandboxFromTheHost.PrebuiltDecisionTest do
  @moduledoc """
  Promoted out of the archived change prewarm-a-beam-sandbox-from-the-host.

  Which answers of the target's lock check start a publish from the prebuilt
  set (`sandbox/FR-111/S3`, `sandbox/FR-111/S4`, `sandbox/FR-111/S6`).

  ## The wrong implementations this is written against

  One that starts only a `"match"` from the prebuilt set. OBSERVED 2026-09-21:
  the app published from workspace `01a0c3c2-829f-7b1c-bcc1-df6f77656698` has
  no `mix.lock`, so it built cold even where a prebuilt set existed, and the
  only remedy offered was to materialize again for a file nobody can see.

  One that builds a differing lock cold. OBSERVED 2026-10-21: three packages
  differed and all 68 compiled, five minutes of a six-minute publish. `cp -n`
  keeps the tenant's lock, so `mix deps.get` refetches what it names.

  One that treats an answer it does not recognise as a match. That answer is
  a lock check that printed something unexpected, and the safe build is the
  slow one.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Workers.DeploymentWorker

  describe "a commit without a lock" do
    @tag subject: [
           "Lagrange.Hosting.Workers.DeploymentWorker/starts-from-prebuilt-set",
           "sandbox/FR-111/S3"
         ]
    test "starts from the prebuilt set" do
      assert DeploymentWorker.starts_from_prebuilt?("missing")
    end

    @tag subject: "Lagrange.Hosting.Workers.DeploymentWorker/matching-lock-still-does"
    test "a matching lock still does" do
      assert DeploymentWorker.starts_from_prebuilt?("match")
    end
  end

  describe "a lock that differs" do
    @tag subject: [
           "Lagrange.Hosting.Workers.DeploymentWorker/differing-lock-starts-from-prebuilt-set",
           "sandbox/FR-111/S6"
         ]
    test "starts from the prebuilt set too" do
      assert DeploymentWorker.starts_from_prebuilt?("differs")
    end

    @tag subject: [
           "Lagrange.Hosting.Workers.DeploymentWorker/answer-nobody-recognises-builds-without",
           "sandbox/FR-111/S4"
         ]
    test "an answer nobody recognises builds without it too" do
      refute DeploymentWorker.starts_from_prebuilt?("cmp: mix.lock: Permission denied")
      refute DeploymentWorker.starts_from_prebuilt?("")
    end
  end
end
