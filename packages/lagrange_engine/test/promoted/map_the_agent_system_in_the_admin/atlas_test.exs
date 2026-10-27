defmodule Lagrange.Promoted.MapTheAgentSystemInTheAdmin.AtlasTest do
  @moduledoc "The atlas is derived from the code, and a role says what it reads (`agents/FR-278`)."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Atlas
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipeline.Stage

  defmodule Reviewer do
    alias Lagrange.Engine.Roles.OutputContract

    def reads, do: ["objective", "handoff.output.verified"]

    def contracts,
      do: %{
        plan: OutputContract.new([{"approach", ~s("<how>")}]),
        execute: OutputContract.new([{"verdict", ~s("<ok>")}, {"notes", ~s("<notes>")}])
      }
  end

  defp with_reviewer(fun) do
    previous = Lagrange.Config.get_env(:lagrange_engine, Atlas)

    stages =
      Enum.map(Pipeline.stages(), fn
        %Stage{role: :verifier} = stage -> %{stage | next: {:role, :reviewer}}
        stage -> stage
      end) ++ [%Stage{role: :reviewer, next: :complete}]

    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Atlas => [stages: stages, modules: %{reviewer: Reviewer}]
    })

    try do
      fun.()
    after
      if previous,
        do: LagrangeTestKit.Config.with_config(:lagrange_engine, %{Atlas => previous}),
        else: LagrangeTestKit.Config.without_config(:lagrange_engine, [Atlas])
    end
  end

  describe "an output nobody reads is flagged" do
    @tag subject: "Lagrange.Engine.Atlas/fixture-role-notes-is-unconsumed"
    test "the fixture role's notes is unconsumed, and the shipped pipeline has no such finding" do
      atlas =
        with_reviewer(fn -> Atlas.build(plan: :paid) end)

      assert "reviewer.notes" in unconsumed(atlas)

      refute Enum.any?(
               unconsumed(Atlas.build(plan: :paid)),
               &String.starts_with?(&1, "reviewer.")
             )
    end
  end

  defp unconsumed(%Atlas{findings: findings}),
    do: for(%{kind: :unconsumed, subject: subject} <- findings, do: subject)
end
