defmodule Lagrange.Loop.Turn.Gate do
  @moduledoc """
  The `gate` turn of `coding-loop/FR-2158`: a `{tier: gate}` task on `:runner`
  runs its commands with no model turn; a red command sends the task to its
  model turn, which the ladder starts on `standard`.
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :gate

  @impl true
  def entry(_task, _ctx), do: :runner

  @impl true
  def tools(_ctx), do: nil

  @impl true
  def schema, do: nil

  @impl true
  def prompt(_task, _args), do: ""

  @impl true
  def next(:findings, _ctx), do: {:turn, :first}
  def next(_outcome, _ctx), do: :tick
end
