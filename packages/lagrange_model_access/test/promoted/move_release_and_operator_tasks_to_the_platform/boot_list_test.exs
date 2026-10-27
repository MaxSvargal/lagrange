defmodule Lagrange.Promoted.MoveReleaseAndOperatorTasksToThePlatform.BootListTest do
  @moduledoc """
  Promoted out of the archived change move-release-and-operator-tasks-to-the-platform.

  `platform/FR-052/S1` -- a second product starts the platform without the
  builder's processes: the platform's process list holds its own, the
  engine's and model access's supervisors, and nothing of the builder.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Platform.Application, as: Platform
  alias Lagrange.Platform.TestRepo

  @builder ~w(Hosting Routing Design Build Studio)

  @tag scenario: "platform/FR-052/S1"
  test "the platform's list starts the platform's supervisors and none of the builder's processes" do
    modules =
      TestRepo
      |> Platform.children([], oban: Platform.oban_config(TestRepo, queues: [commands: 1]))
      |> Enum.map(&module/1)

    for supervisor <- [
          Lagrange.Platform.Supervisor,
          Lagrange.Engine.Supervisor,
          Lagrange.ModelAccess.Supervisor
        ],
        do: assert(supervisor in modules)

    assert [] == Enum.filter(modules, &axonn?/1)
    assert [] == Enum.filter(Process.registered(), &builder?/1)
  end

  defp module(%{start: {module, _fun, _args}}), do: module
  defp module({module, _arg}), do: module
  defp module(module) when is_atom(module), do: module

  defp axonn?(name), do: match?(["Axonn" | _], split(name))

  defp builder?(name) do
    case split(name) do
      ["Axonn", context | _rest] -> context in @builder
      _other -> false
    end
  end

  defp split(name) do
    Module.split(name)
  rescue
    ArgumentError -> []
  end
end
