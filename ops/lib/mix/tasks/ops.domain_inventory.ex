defmodule Mix.Tasks.Ops.DomainInventory do
  @shortdoc "Lists the Ash domains and their resources"

  @moduledoc """
  Capability inventory. Principle VIII binds a capability directory
  under `openspec/specs/` to exactly one `Ash.Domain`, so this list is the
  authority on what those directories may be called. Read it out of the running
  umbrella rather than out of prose -- deriving it from a document is how
  `TODO(DOMAINS)` came to sit unresolved through two versions of the invariants.

      mix ops.domain_inventory
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(_argv) do
    resources_of = fn module ->
      if Code.ensure_loaded?(module) and function_exported?(module, :spark_dsl_config, 0) do
        try do
          Ash.Domain.Info.resources(module)
        rescue
          _ -> []
        end
      else
        []
      end
    end

    for app <- [:axonn, :axonn_web, :ash_sandbox] do
      Application.load(app)

      domains =
        (Application.spec(app, :modules) || [])
        |> Enum.map(&{&1, resources_of.(&1)})
        |> Enum.reject(fn {_module, resources} -> resources == [] end)
        |> Enum.sort()

      if domains != [] do
        IO.puts(to_string(app))

        for {domain, resources} <- domains do
          IO.puts("  #{inspect(domain)} (#{length(resources)} resources)")
          for resource <- resources, do: IO.puts("    - #{inspect(resource)}")
        end
      end
    end
  end
end
