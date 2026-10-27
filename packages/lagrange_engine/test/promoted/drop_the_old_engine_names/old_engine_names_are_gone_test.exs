defmodule Lagrange.Promoted.DropTheOldEngineNames.OldEngineNamesAreGoneTest do
  @moduledoc """
  Promoted out of the archived change drop-the-old-engine-names.

  `engine/FR-427/S1` -- no module is named under `Axonn.Agents`.
  `engine/FR-427/S2` -- no relation, stored job or queue keeps an old name.
  `engine/FR-427/S4` -- no `:agent_runs` queue is configured.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  @old_tables ~w(agent_runs agent_run_stages agent_decision_gates
                 agent_run_stage_tool_counts agent_experiments agent_experiment_arms
                 agent_experiment_assignments agent_golden_sets agent_replays
                 agent_replay_pairs agent_project_plans reply_suggestions agent_messages
                 agent_threads agent_run_events agent_run_cursors agent_run_directives
                 agent_run_walls agent_profile_layers agent_prompt_versions
                 agent_tenant_admissions)

  @tag scenario: "engine/FR-427/S1"
  test "no module is named under Axonn.Agents" do
    modules =
      for {app, _, _} <- Application.loaded_applications(),
          app |> Atom.to_string() |> String.starts_with?("axonn"),
          {:ok, modules} = :application.get_key(app, :modules),
          module <- modules,
          do: module

    assert :lagrange_engine in Enum.map(Application.loaded_applications(), &elem(&1, 0))
    assert Enum.filter(modules, &match?(["Axonn", "Agents" | _], Module.split(&1))) == []
  end

  @tag scenario: "engine/FR-427/S2"
  test "no relation or stored job keeps an old name" do
    %{rows: relations} =
      Repo.query!(
        "SELECT relname FROM pg_class WHERE relnamespace = 'public'::regnamespace AND relname = ANY($1)",
        [@old_tables]
      )

    assert relations == []

    %{rows: [[jobs]]} =
      Repo.query!(
        "SELECT count(*) FROM oban_jobs WHERE worker LIKE 'Axonn.Agents.%' OR queue = 'agent_runs'"
      )

    assert jobs == 0
  end

  @tag scenario: "engine/FR-427/S4"
  test "no agent_runs queue is configured" do
    queues = Application.fetch_env!(:lagrange_engine, Lagrange.Engine)[:queues]

    assert Keyword.has_key?(queues, :stages)
    refute Keyword.has_key?(queues, :agent_runs)
  end
end
