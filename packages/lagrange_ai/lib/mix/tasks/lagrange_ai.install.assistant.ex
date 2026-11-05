if Code.ensure_loaded?(Igniter) and Code.ensure_loaded?(LagrangeGen) do
  defmodule Mix.Tasks.LagrangeAi.Install.Assistant do
    use Boundary, classify_to: LagrangeAi
    @example "mix lagrange_ai.install.assistant"
    @moduledoc """
    Gives the chat tools that act as the person asking:
    `<App>.Assistant` reads what the person may read and proposes the
    application's operations, which run only when the person confirms. A
    plan field marked `"searchable": true` gets an embedding, and the
    closest rows the person may read are handed to the model as passages.

    ```bash
    #{@example}
    ```
    """
    @moduledoc tier: :public
    @shortdoc "Gives the chat tools that act as the person asking"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :lagrange,
        example: @example,
        composes: ["lagrange_ai.install.chat"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      prefix = LagrangeGen.prefix(igniter)
      web_module = LagrangeGen.web(igniter)
      spell = &LagrangeGen.spell(igniter, &1)
      searchable = searchable(igniter)

      igniter
      |> Igniter.compose_task("lagrange_ai.install.chat", [])
      |> LagrangeGen.create_module(
        Module.concat(prefix, Assistant),
        spell.(template("assistant/assistant.ex"))
        |> String.replace("@searchable []", "@searchable #{inspect(searchable)}")
      )
      |> LagrangeGen.create_module(
        Module.concat([prefix, Assistant, Nearest]),
        spell.(template("assistant/nearest.ex"))
      )
      |> LagrangeGen.create_module(
        Module.concat([prefix, Assistant, Stale]),
        spell.(template("assistant/stale.ex"))
      )
      |> then(
        &Enum.reduce(searchable, &1, fn entry, igniter -> embeddable(igniter, entry, spell) end)
      )
      |> LagrangeGen.append("AGENTS.md", "\n## Assistant\n", spell.(guide()))
      |> LagrangeGen.create_module(
        Module.concat(web_module, AssistantTest),
        spell.(template("assistant/assistant_test.exs")),
        :test
      )
    end

    defp template(file), do: LagrangeGen.Template.read(:lagrange_ai, file)

    defp searchable(igniter) do
      with {:ok, json} <- LagrangeGen.Plan.read(),
           %LagrangeGen.Plan{entities: entities} <- LagrangeGen.Plan.decode!(json) do
        for entity <- entities,
            LagrangeGen.Plan.scope(entity) in ["account", "organization"],
            fields =
              for(
                %{"searchable" => true, "name" => name} <- entity["fields"] || [],
                do: String.to_atom(name)
              ),
            fields != [],
            resource = LagrangeGen.resource(igniter, LagrangeGen.camelize(entity["name"])),
            elem(Igniter.Project.Module.module_exists(igniter, resource), 0),
            do: {resource, fields}
      else
        _no_plan -> []
      end
    end

    defp embeddable(igniter, {resource, fields}, spell) do
      path = LagrangeGen.module_path(igniter, resource)

      igniter
      |> LagrangeGen.insert(
        path,
        "MyApp.Assistant.Nearest" |> spell.(),
        ~r/  actions do\n/,
        fn match ->
          match <>
            spell.("""
                read :nearest do
                  description "The rows closest in meaning to the query, as the person may read them."
                  argument :query, {:array, :float}, allow_nil?: false
                  prepare MyApp.Assistant.Nearest
                end

                update :embed do
                  description "Stores the embedding of the row's searchable text."
                  accept [:embedding]
                end

            """)
        end
      )
      |> LagrangeGen.insert(path, "attribute :embedding", ~r/  attributes do\n/, fn match ->
        spell.("""
          changes do
            change {MyApp.Assistant.Stale, fields: #{inspect(fields)}}, on: [:update]
          end

        """) <>
          match <>
          """
              attribute :embedding, {:array, :float} do
                public? false
              end

          """
      end)
    end

    defp guide do
      """

      ## Assistant

      `MyApp.Assistant` gives the chat its tools. `list_<table>` reads the
      rows of a resource with policies, as the person asking, in their
      organization. Each operation of `Operations.operations/0` is a tool
      that only proposes: the person confirms it in the chat and it runs as
      them. A resource without policies is never offered.

      A plan field marked `"searchable": true` has an `embedding` column.
      Each question embeds the rows the person may read that have none yet,
      then hands the model the closest eight as passages. A change to the
      field clears the embedding. Without the database's `vector` extension
      the chat answers without passages and logs that retrieval is
      unavailable.
      """
    end
  end
end
