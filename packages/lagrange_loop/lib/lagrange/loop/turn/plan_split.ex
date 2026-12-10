defmodule Lagrange.Loop.Turn.PlanSplit do
  @moduledoc """
  The planner turn that splits a task into subtasks the plan check accepts:
  the rest of an overflowed task (`coding-loop/FR-469`) or, before its first
  turn, a task whose estimate passes the soft share. It runs on the planner
  entry with no idle-round wall.
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  alias Lagrange.Loop.Prompt

  @impl true
  def name, do: :plan_split

  @impl true
  def entry(_task, _ctx), do: :planner

  @impl true
  def idle_rounds?, do: false

  @impl true
  def prompt(task, %{presplit: soft, fields: fields, first: first, cap: cap}),
    do: Prompt.presplit(fields, task, soft, first, cap)

  def prompt(task, %{fields: fields, note: note, first: first, cap: cap}),
    do: Prompt.split(fields, task, note, first, cap)
end
