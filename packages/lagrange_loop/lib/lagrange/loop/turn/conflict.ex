defmodule Lagrange.Loop.Turn.Conflict do
  @moduledoc """
  The answer turn that hands its coder a base or kept-diff conflict to resolve
  (`coding-loop/FR-382`): the answer's prompt and the conflict's instructions.
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  alias Lagrange.Loop.Prompt

  @impl true
  def name, do: :conflict

  @impl true
  def prompt(_task, %{prompt: prompt, conflict: conflict} = args),
    do: prompt <> "\n" <> conflict_text(conflict, args)

  defp conflict_text(%{kind: "merge", paths: paths}, %{worktree: wt, brings: brings, ref: ref}) do
    "The base #{brings} conflicts with the branch: the runner left its merge in progress " <>
      "with conflicts in #{Prompt.unmerged(paths)}. Resolve these paths, stage them and commit " <>
      "the merge with `git -C #{wt} commit --no-edit`; then put the task's kept diff back with " <>
      "`git -C #{wt} cherry-pick --no-commit #{ref} && git -C #{wt} reset -q` " <>
      "and go on with the task, leaving its changes uncommitted."
  end

  defp conflict_text(%{kind: "kept", paths: paths}, _args) do
    "The task's kept diff conflicts with the branch: the runner put it back with conflict " <>
      "markers in #{Prompt.unmerged(paths)} and nothing staged. Resolve the markers and go on " <>
      "with the task, leaving its changes uncommitted."
  end

  defp conflict_text(%{kind: "uncommitted", paths: paths, ref: ref}, _args) do
    "The files the worktree held uncommitted when the answer came, saved under #{ref}, " <>
      "conflict with the task's kept diff: the runner put them back with conflict markers in " <>
      "#{Prompt.unmerged(paths)} and nothing staged. Resolve the markers and go on with the task, " <>
      "leaving its changes uncommitted."
  end
end
