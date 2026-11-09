defmodule Gatehouse.OpenSpec.TickedWithoutContract do
  @moduledoc """
  A task is ticked only in a change whose contract is approved
  (`verification/FR-1142`): a change that is not `skip_specs: true`, has a
  task ticked in its `tasks.md` and holds no `contract.yaml` fails, naming
  the change, the first ticked task and, when one waits there, the proposed
  contract that `mix gatehouse.openspec.approve` would move into place
  (`--reapprove` for an `in-progress` change, `verification/FR-1103`).
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Metadata, Tasks, Tree}

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    root |> Tree.load(settings) |> tree_findings(settings)
  end

  defp tree_findings(%Tree{root: root} = tree, settings) do
    for change <- tree.changes,
        Metadata.text(change.metadata, "skip_specs") != "true",
        not File.regular?(Path.join([root, change.dir, "contract.yaml"])),
        [first | _] = ticked <- [ticked(change)],
        do: finding(root, settings, change, first, length(ticked))
  end

  defp ticked(change), do: Enum.filter(Tasks.parse(change.tasks), &(&1.box == :ticked))

  defp finding(root, settings, change, first, count) do
    %Finding{
      rule: "ticked without a contract",
      file: change.tasks_path,
      line: first.line,
      message:
        "#{change.id}: #{count_of(count)} ticked (first #{first.id || "at this line"}), " <>
          "but it has no approved contract.yaml; " <> remedy(root, settings, change)
    }
  end

  defp count_of(1), do: "1 task is"
  defp count_of(n), do: "#{n} tasks are"

  defp remedy(root, settings, change) do
    proposed = settings[:proposed_contract]

    if proposed && File.regular?(Path.join([root, change.dir, proposed])),
      do:
        "`mix gatehouse.openspec.approve #{change.id}#{flag(change)}` moves #{proposed} into place",
      else: "write a proposed contract and have a person approve it"
  end

  defp flag(change),
    do:
      if(Metadata.text(change.metadata, "status") == "in-progress", do: " --reapprove", else: "")
end
