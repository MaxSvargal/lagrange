defmodule Axonn.Engine.Test.ProductWords do
  @moduledoc """
  A vocabulary's values less the roles and gate kinds only the test
  pipelines (`Axonn.Engine.Test.*`) declare: those are registered under test
  and reach no person, so a grader of the product's words leaves them out.
  """

  alias Axonn.Engine.Pipelines

  @spec values(module()) :: [atom()]
  def values(Axonn.Engine.Role),
    do: Axonn.Engine.Role.values() -- (only_fixtures(:roles) ++ only_fixtures(:retired_stages))

  def values(Axonn.Engine.GateKind), do: Axonn.Engine.GateKind.values() -- only_fixtures(:gates)
  def values(vocabulary), do: vocabulary.values()

  defp only_fixtures(section) do
    {fixtures, product} = Enum.split_with(Pipelines.names(), &fixture?/1)
    declared(fixtures, section) -- declared(product, section)
  end

  defp fixture?(name),
    do: String.starts_with?(inspect(Pipelines.table!(name).module), "Axonn.Engine.Test.")

  defp declared(names, section),
    do:
      names
      |> Enum.flat_map(&(Pipelines.table!(&1) |> Map.fetch!(section) |> names()))
      |> Enum.uniq()

  defp names(declared) when is_map(declared), do: Map.keys(declared)
  defp names(declared), do: declared
end
