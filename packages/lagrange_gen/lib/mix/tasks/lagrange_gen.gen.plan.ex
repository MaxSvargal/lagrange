if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Plan do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.plan .lagrange/plan.json"
    @moduledoc """
    Applies every entity and operation of a plan file the application does not
    have yet, wires the accounts again when the plan has them, then generates
    one migration for all of them.
    An entity the application already has gets the plan's missing fields as
    optional ones, so its rows and forms keep saving.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Applies a whole plan: its entities, operations and one migration"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange_gen, example: @example, positional: [:plan]}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      path = igniter.args.positional.plan

      plan =
        case File.read(path) do
          {:ok, json} -> LagrangeGen.Plan.decode!(json)
          {:error, reason} -> Mix.raise("Cannot read #{path}: #{:file.format_error(reason)}")
        end

      igniter
      |> backend(plan)
      |> then(&Enum.reduce(plan.entities, &1, fn entity, igniter -> entity(igniter, entity) end))
      |> then(&Enum.reduce(plan.operations, &1, fn op, igniter -> operation(igniter, op) end))
      |> accounts(plan)
      |> one_codegen(Path.basename(path, ".json"))
    end

    # After the entities, so the claim and the seeds read the plan applied
    # (`platform/FR-225`).
    defp accounts(igniter, plan) do
      if LagrangeGen.Plan.accounts?(plan),
        do: LagrangeGen.Accounts.Igniter.rewire(igniter, plan),
        else: igniter
    end

    defp backend(igniter, %{entities: []}), do: igniter

    defp backend(igniter, _plan) do
      {exists?, igniter} =
        Igniter.Project.Module.module_exists(igniter, LagrangeGen.repo(igniter))

      if exists?,
        do: igniter,
        else: igniter |> data_layer() |> Igniter.compose_task("lagrange_gen.gen.backend", [])
    end

    defp data_layer(igniter) do
      if Code.ensure_loaded?(AshPostgres.DataLayer) do
        igniter
      else
        igniter
        |> Igniter.Project.Deps.add_dep({:ash, "~> 3.31"})
        |> Igniter.Project.Deps.add_dep({:ash_postgres, "~> 2.12"})
        |> Igniter.Project.Deps.add_dep({:ash_phoenix, "~> 2.3"})
        |> Igniter.apply_and_fetch_dependencies(yes: true)
      end
    end

    defp new_operation?(igniter, op) do
      path = LagrangeGen.web_dir(igniter) <> "/operations.ex"

      case File.read(path) do
        {:ok, source} -> not String.contains?(source, "def run(:#{op["slug"]},")
        {:error, _absent} -> true
      end
    end

    defp entity(igniter, entity) do
      name = LagrangeGen.camelize(entity["name"])
      fields = entity["fields"] || []

      {exists?, igniter} =
        Igniter.Project.Module.module_exists(igniter, LagrangeGen.resource(igniter, name))

      if exists? do
        Enum.reduce(fields, igniter, fn field, igniter ->
          Igniter.compose_task(igniter, "lagrange_gen.gen.field", [name, field(field, false)])
        end)
      else
        argv = [name | Enum.map(fields, &field(&1, &1["required"]))]
        Igniter.compose_task(igniter, "lagrange_gen.gen.entity", argv)
      end
    end

    defp field(field, required?) do
      "#{field["name"]}:#{field["type"] || "string"}" <> if(required?, do: ":required", else: "")
    end

    defp operation(igniter, op) do
      if new_operation?(igniter, op), do: compose_operation(igniter, op), else: igniter
    end

    defp compose_operation(igniter, op) do
      argv =
        [op["slug"], "--entity", op["entity"], "--kind", op["kind"] || "create"] ++
          inputs(op["inputs"] || []) ++ ["--page", op["page"] || "/"]

      Igniter.compose_task(igniter, "lagrange_gen.gen.operation", argv)
    end

    defp inputs([]), do: []
    defp inputs(inputs), do: ["--inputs", Enum.join(inputs, ",")]

    defp one_codegen(igniter, name) do
      tasks = Enum.reject(igniter.tasks, &(elem(&1, 0) == "ash.codegen"))
      LagrangeGen.codegen(%{igniter | tasks: tasks}, name)
    end
  end
end
