defmodule Lagrange.Hosting.DeploymentPhaseTimesTest do
  @moduledoc "`sandbox/FR-257/S1`: each advance of a deployment stamps the state it entered."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Artifact
  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project

  @tag scenario: "sandbox/FR-257/S1"
  test "each advance stamps its state and the first working one starts the clock" do
    ended = deployment([:proving, :building, :failed])

    assert ended.phase_times |> Map.keys() |> Enum.sort() == ["building", "failed", "proving"]

    assert {:ok, proving, _} = DateTime.from_iso8601(ended.phase_times["proving"])
    assert DateTime.compare(ended.started_at, proving) != :gt
    assert {:ok, building, _} = DateTime.from_iso8601(ended.phase_times["building"])
    assert DateTime.compare(ended.started_at, building) != :gt
  end

  defp deployment(path) do
    owner_ref = Ash.UUID.generate()

    project =
      Ash.create!(Project, %{owner_ref: owner_ref, name: "timed"},
        action: :create,
        authorize?: false
      )

    environment =
      Ash.create!(
        Environment,
        %{
          project_id: project.id,
          name: "live",
          target_stack: :elixir,
          template_name: "elixir",
          purpose: :production
        },
        action: :create,
        authorize?: false
      )

    commit = 20 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)

    artifact =
      Ash.create!(
        Artifact,
        %{
          owner_ref: owner_ref,
          project_ref: project.id,
          source_environment_ref: environment.id,
          commit_sha: commit,
          tree_sha: "t" <> commit,
          migration_versions: []
        },
        action: :build,
        authorize?: false
      )

    deployment =
      Ash.create!(
        Deployment,
        %{
          owner_ref: owner_ref,
          environment_ref: environment.id,
          artifact_ref: artifact.id,
          tier: :restart,
          tier_reason: "the diff touches configuration"
        },
        action: :admit,
        authorize?: false
      )

    Enum.reduce(path, deployment, fn state, acc ->
      Ash.update!(acc, %{to: state}, action: :advance, authorize?: false)
    end)
  end
end
