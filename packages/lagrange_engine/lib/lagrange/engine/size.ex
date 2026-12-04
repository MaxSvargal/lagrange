defmodule Lagrange.Engine.Size do
  @moduledoc """
  A coder stage's size facts (`agents/FR-289`), read from its plan, its
  input and the run's request, and the files its execute pass touched.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Escalation
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.PromptSource
  alias Lagrange.Engine.Run

  @type t :: %{String.t() => non_neg_integer() | boolean() | map() | nil}

  @doc """
  The size of a coder plan: its steps (its own, else the planner's), its
  files, whether one is a migration, the escalation bounds it is read
  against, and the product's measures of the request (`measures/2`).
  """
  @spec of_plan(map(), map(), Run.t(), keyword()) :: t()
  def of_plan(plan, input, %Run{} = run, ash) do
    files = plan |> Map.get("files") |> List.wrap() |> Enum.filter(&is_binary/1)

    %{
      "steps" => length(steps(plan, input)),
      "files" => length(files),
      "schema_change" => Enum.any?(files, &migration?/1),
      "files_touched" => nil,
      "bounds" => Escalation.bounds(run)
    }
    |> Map.merge(PromptSource.measures(Pipelines.prompt_source(run), run, ash))
  end

  @doc "The size with the files an execute pass wrote."
  @spec touched(t() | nil, map()) :: t() | nil
  def touched(nil, _output), do: nil

  def touched(size, %{"files" => files}) when is_list(files) do
    paths = files |> Enum.map(&Map.get(&1, "path")) |> Enum.filter(&is_binary/1) |> Enum.uniq()

    size
    |> Map.put("files_touched", length(paths))
    |> Map.update(
      "schema_change",
      false,
      &(&1 or Enum.any?(paths, fn path -> migration?(path) end))
    )
  end

  def touched(size, _output), do: size

  @doc "Whether `path` is a database migration."
  @spec migration?(String.t()) :: boolean()
  def migration?(path), do: String.contains?(path, "migrations/")

  defp steps(%{"steps" => [_ | _] = own}, _input), do: own
  defp steps(_plan, %{"plan" => [_ | _] = steps}), do: steps

  defp steps(_plan, %{"handoff" => %{"output" => %{"steps" => steps}}}) when is_list(steps),
    do: steps

  defp steps(_plan, _input), do: []
end
