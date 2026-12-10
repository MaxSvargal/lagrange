defmodule Lagrange.Loop.Turn.Merge do
  @moduledoc """
  The coder turn that resolves a base conflict under `standing: [base_moved: :merge]`
  (`coding-loop/FR-470`), launched as `merge_main` for the account window gate.
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :merge

  @impl true
  def prompt(_task, %{fields: fields, base: base, worktree: worktree, paths: paths}),
    do: Lagrange.Loop.Prompt.merge(fields, base, worktree, paths)

  @impl true
  def launch_kind, do: :merge_main
end
