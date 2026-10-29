defmodule Lagrange.Hosting.Test.FixtureProductTest do
  @moduledoc "`testing/FR-312`: a hosting test runs the engine's fixture product."
  use Lagrange.Platform.DataCase, async: true

  @tag given: [:deployment, :run]
  @tag scenario: "testing/FR-312/S3"
  test "a run takes the fixture's first route and shares the deployment's project", context do
    %{project: project, run: run, environment: environment} = context

    assert {run.pipeline, run.route, run.current_stage} == {:fixture, :report, :report_writer}
    assert run.project_id == project.id
    assert environment.project_id == project.id
  end

  @tag given: [run: [route: :signing]]
  @tag scenario: "testing/FR-312/S3"
  test "a run on a later route starts at its role", %{run: run} do
    assert {run.route, run.current_stage} == {:signing, :report_signer}
  end
end
