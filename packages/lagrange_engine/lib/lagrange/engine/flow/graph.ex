defmodule Lagrange.Engine.Flow.Graph do
  @moduledoc """
  A flow's dependency graph (`agents/FR-478`): a step reads the steps its
  `inputs` name, and a map also reads the step it maps over.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Flow.Step

  @doc "The steps that read `target`, directly or transitively, in declaration order."
  @spec dependants([Step.t()], atom()) :: [atom()]
  def dependants(steps, target) do
    reached = grow(steps, MapSet.new([target]), &reads/1)
    for step <- steps, step.name != target, MapSet.member?(reached, step.name), do: step.name
  end

  @doc "The steps `name` reads, directly or transitively, in declaration order."
  @spec upstream([Step.t()], atom()) :: [atom()]
  def upstream(steps, name) do
    read = Map.new(steps, &{&1.name, reads(&1)})
    reached = ancestors(read, Map.get(read, name, []), MapSet.new())
    for step <- steps, MapSet.member?(reached, step.name), do: step.name
  end

  defp grow(steps, reached, reads) do
    grown =
      Enum.reduce(steps, reached, fn step, acc ->
        if Enum.any?(reads.(step), &MapSet.member?(acc, &1)),
          do: MapSet.put(acc, step.name),
          else: acc
      end)

    if MapSet.equal?(grown, reached), do: reached, else: grow(steps, grown, reads)
  end

  defp ancestors(_read, [], reached), do: reached

  defp ancestors(read, [name | rest], reached) do
    if MapSet.member?(reached, name),
      do: ancestors(read, rest, reached),
      else: ancestors(read, Map.get(read, name, []) ++ rest, MapSet.put(reached, name))
  end

  defp reads(%Step{over: {source, _key}} = step), do: Enum.uniq([source | step.inputs || []])
  defp reads(%Step{} = step), do: step.inputs || []
end
