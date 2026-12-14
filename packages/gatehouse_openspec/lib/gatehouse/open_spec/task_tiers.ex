defmodule Gatehouse.OpenSpec.TaskTiers do
  @moduledoc """
  Each open task's `{tier: NAME}` names a tier `openspec: [tiers:]` lists
  (`verification/FR-9144`): an open task line whose tier the list does not
  hold is a finding naming the change, the task and the allowed names.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Tasks, Tree}

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    allowed = Enum.map(settings[:tiers], &to_string/1)

    for change <- Tree.load(root, settings).changes,
        task <- Tasks.parse(change.tasks),
        task.box == :open,
        tier <- [task.markers["tier"]],
        is_binary(tier) and tier not in allowed,
        do: finding(change, task, tier, allowed)
  end

  defp finding(change, task, tier, allowed) do
    %Finding{
      rule: "unknown task tier",
      file: change.tasks_path,
      line: task.line,
      message:
        "#{change.id} #{task.id || "at this line"}: tier `#{tier}` is not one of " <>
          Enum.map_join(allowed, ", ", &"`#{&1}`")
    }
  end
end
