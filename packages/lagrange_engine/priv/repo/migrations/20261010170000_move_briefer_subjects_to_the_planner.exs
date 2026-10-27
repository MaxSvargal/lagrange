defmodule Lagrange.Repo.Migrations.MoveBrieferSubjectsToThePlanner do
  @moduledoc """
  Moves the stored `briefer` profile layers onto the planner's `brief` and
  `settle` subjects, and a planner prompt version's `execute` text onto the
  `accept` call that now carries it (`agents/FR-268`).
  """

  use Ecto.Migration

  @doc "The statements `up/0` runs."
  def statements do
    [
      "UPDATE agent_profile_layers SET subject = 'planner' || substr(subject, 8) " <>
        "WHERE subject LIKE 'briefer.brief%' OR subject LIKE 'briefer.settle%'",
      "UPDATE agent_profile_layers AS layer " <>
        "SET subject = 'planner.brief' || substr(layer.subject, 8) " <>
        "WHERE layer.subject IN ('briefer', 'briefer.plan', 'briefer.execute') " <>
        "AND NOT EXISTS (SELECT 1 FROM agent_profile_layers AS taken " <>
        "WHERE taken.subject = 'planner.brief' || substr(layer.subject, 8) " <>
        "AND taken.scope_kind = layer.scope_kind " <>
        "AND taken.scope_key IS NOT DISTINCT FROM layer.scope_key)",
      "UPDATE agent_prompt_versions " <>
        "SET methods = (methods - 'execute') || jsonb_build_object('accept', methods -> 'execute') " <>
        "WHERE subject = 'planner' AND methods ? 'execute' AND NOT methods ? 'accept'"
    ]
  end

  def up, do: Enum.each(statements(), &execute/1)

  def down do
    execute(
      "UPDATE agent_prompt_versions " <>
        "SET methods = (methods - 'accept') || jsonb_build_object('execute', methods -> 'accept') " <>
        "WHERE subject = 'planner' AND methods ? 'accept' AND NOT methods ? 'execute'"
    )
  end
end
