defmodule Lagrange.Engine.Artifacts.StageFields do
  @moduledoc "Extracts the engine's durable artifact types from a stage's own fields (`agents/FR-439`)."
  @moduledoc tier: :internal

  @doc "The stage's `output` field."
  @spec output(term(), map()) :: {:ok, map()} | :none
  def output(_run, stage), do: field(stage, :output)

  @doc "The stage's `plan` field."
  @spec plan(term(), map()) :: {:ok, map()} | :none
  def plan(_run, stage), do: field(stage, :plan)

  @doc "The stage's `self_check_detail` field."
  @spec self_check_detail(term(), map()) :: {:ok, map()} | :none
  def self_check_detail(_run, stage), do: field(stage, :self_check_detail)

  @doc "The stage's `size` field."
  @spec size(term(), map()) :: {:ok, map()} | :none
  def size(_run, stage), do: field(stage, :size)

  @doc "Nothing: a type written by its own path, never from a stage's fields."
  @spec none(term(), map()) :: :none
  def none(_run, _stage), do: :none

  defp field(stage, key) do
    case Map.get(stage, key) do
      nil -> :none
      value -> {:ok, value}
    end
  end
end
