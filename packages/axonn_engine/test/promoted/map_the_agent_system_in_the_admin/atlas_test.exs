defmodule Axonn.Promoted.MapTheAgentSystemInTheAdmin.AtlasTest do
  @moduledoc "The atlas is derived from the code, and a role says what it reads (`agents/FR-278`)."
  use ExUnit.Case, async: true

  alias Axonn.Engine.Atlas
  alias Axonn.Engine.Pipeline
  alias Axonn.Engine.Pipeline.Stage

  defmodule Reviewer do
    alias Axonn.Engine.Roles.OutputContract

    def reads, do: ["objective", "handoff.output.verified"]

    def contracts,
      do: %{
        plan: OutputContract.new([{"approach", ~s("<how>")}]),
        execute: OutputContract.new([{"verdict", ~s("<ok>")}, {"notes", ~s("<notes>")}])
      }
  end

  defp with_reviewer(fun) do
    previous = Axonn.Config.get_env(:axonn_engine, Atlas)

    stages =
      Enum.map(Pipeline.stages(), fn
        %Stage{role: :verifier} = stage -> %{stage | next: {:role, :reviewer}}
        stage -> stage
      end) ++ [%Stage{role: :reviewer, next: :complete}]

    Axonn.TestKit.Config.with_config(:axonn_engine, %{
      Atlas => [stages: stages, modules: %{reviewer: Reviewer}]
    })

    try do
      fun.()
    after
      if previous,
        do: Axonn.TestKit.Config.with_config(:axonn_engine, %{Atlas => previous}),
        else: Axonn.TestKit.Config.without_config(:axonn_engine, [Atlas])
    end
  end

  describe "an output nobody reads is flagged" do
    @tag subject: "Axonn.Engine.Atlas/fixture-role-notes-is-unconsumed"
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
