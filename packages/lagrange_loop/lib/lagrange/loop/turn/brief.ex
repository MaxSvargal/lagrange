defmodule Lagrange.Loop.Turn.Brief do
  @moduledoc """
  The brief turn of `coding-loop/FR-2164`: before the coder of a thin `deep`
  task starts, one turn on the planner entry, with the scout of
  `coding-loop/FR-2160`, appends the files, functions and scenario ids the
  task concerns to its text and re-tiers it `standard` or keeps `deep` with
  `{briefed: REASON}`. The runner checks the edit and keeps it uncommitted.
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :brief

  @impl true
  def entry(_task, _ctx), do: :planner

  @impl true
  def idle_rounds?, do: false

  @impl true
  def prompt(task, %{fields: fields, missing: missing}),
    do: Lagrange.Loop.Prompt.brief(fields, task, missing)
end
