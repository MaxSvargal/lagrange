defmodule Gatehouse.OpenSpec.ScenarioSkeleton do
  @moduledoc """
  A test for one scenario that fails until its body is written
  (`testing/FR-018`): keyed by the scenario id, named by its title, with
  its steps as comments. Given an action `Mod.fun`, an examples companion
  for that action instead of an `ExUnit.Case` module.
  """
  @moduledoc tier: :public

  @doc "The skeleton's source for `scenario` (as `Gatehouse.OpenSpec.Show.scenario/2` returns it)."
  @spec render(%{id: String.t(), title: String.t(), lines: [String.t()]}, String.t() | nil) ::
          {:ok, String.t()} | {:error, String.t()}
  def render(scenario, action \\ nil)

  def render(%{id: id, title: title, lines: lines}, nil) do
    {:ok,
     """
     defmodule #{module_name(id)}Test do
       use ExUnit.Case, async: true

       @tag scenario: #{inspect(id)}
       test #{inspect(title)} do
     #{comments(lines, "    ")}
         flunk("body not written: #{id}")
       end
     end
     """}
  end

  def render(%{id: id, title: title, lines: lines}, action) do
    case String.split(action, ".") do
      [_, _ | _] = parts ->
        {name, module} = List.pop_at(parts, -1)

        {:ok,
         """
         defmodule #{module_name(id)}Test do
           use Lagrange.Examples, for: {#{Enum.join(module, ".")}, :#{name}}

           # #{title}
         #{comments(lines, "  ")}
           @tag scenario: #{inspect(id)}
           example :scenario_#{String.replace(String.downcase(id), ~r/[^a-z0-9]+/, "_")} do
             expect flunk("body not written: #{id}")
           end
         end
         """}

      _ ->
        {:error, "--action wants Mod.action, got #{action}"}
    end
  end

  defp comments(lines, indent), do: Enum.map_join(lines, "\n", &(indent <> "# " <> &1))

  defp module_name(id),
    do:
      "Scenario" <>
        (id |> String.split(~r/[^A-Za-z0-9]+/, trim: true) |> Enum.map_join(&String.capitalize/1))
end
