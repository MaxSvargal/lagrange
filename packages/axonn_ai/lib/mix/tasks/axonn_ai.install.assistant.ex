if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.AxonnAi.Install.Assistant do
    @example "mix axonn_ai.install.assistant"
    @moduledoc """
    Gives the chat tools that act as the person asking (`design/FR-343`):
    `<App>.Assistant` reads what the person may read and proposes the
    application's operations, which run only when the person confirms.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Gives the chat tools that act as the person asking"

    use Igniter.Mix.Task

    alias Mix.Tasks.AxonnAi.Install.Chat

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :axonn, example: @example, composes: ["axonn_ai.install.chat"]}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      prefix = AxonnKit.prefix(igniter)
      web_module = AxonnKit.web(igniter)
      spell = &Chat.spell(&1, inspect(prefix), to_string(AxonnKit.app(igniter)))

      igniter
      |> Igniter.compose_task("axonn_ai.install.chat", [])
      |> AxonnKit.create_module(Module.concat(prefix, Assistant), spell.(assistant()))
      |> AxonnKit.append("AGENTS.md", "\n## Assistant\n", spell.(guide()))
      |> AxonnKit.create_module(Module.concat(web_module, AssistantTest), spell.(test()), :test)
    end

    defp guide do
      """

      ## Assistant

      `MyApp.Assistant` gives the chat its tools. `list_<table>` reads the
      rows of a resource with policies, as the person asking, in their
      organization. Each operation of `Operations.operations/0` is a tool
      that only proposes: the person confirms it in the chat and it runs as
      them. A resource without policies is never offered.
      """
    end

    defp assistant do
      ~S'''
      defmodule MyApp.Assistant do
        @moduledoc """
        The chat's tools, each acting as the person asking (`design/FR-343`):
        reads of the resources with policies, and the operations as proposals
        that run only when the person confirms them.
        """

        @domain MyApp.Content
        @operations MyAppWeb.Operations
        @rows 50

        @doc "The tools offered to the model for `person`."
        def tools(person) do
          reads =
            if signed_in?(person),
              do: Enum.map(readable(), &read_tool/1),
              else: []

          reads ++ Enum.map(operations(), &operation_tool/1)
        end

        @doc "Runs the tool `name` for `person`: a read's rows, or an operation's proposal."
        def run(person, "list_" <> table = name, _input) do
          case Enum.find(readable(), &(table(&1) == table)) do
            nil -> {:error, "There is no tool #{name}."}
            resource -> read(resource, person)
          end
        end

        def run(_person, name, input) do
          case Enum.find(operations(), &(Atom.to_string(&1.slug) == name)) do
            nil ->
              {:error, "There is no tool #{name}."}

            operation ->
              inputs = Map.take(input || %{}, ["id" | operation.inputs])
              {:proposal, %{"operation" => name, "inputs" => inputs, "summary" => summary(operation, inputs)}}
          end
        end

        @doc "Runs a confirmed proposal as `person`."
        def confirm(person, %{"operation" => name, "inputs" => inputs}) do
          case Enum.find(operations(), &(Atom.to_string(&1.slug) == name)) do
            nil -> {:refused, ["That action no longer exists."]}
            operation -> apply(@operations, :run, [operation.slug, inputs, person])
          end
        end

        def confirm(_person, _proposal), do: {:refused, ["Nothing to confirm."]}

        defp read(resource, person) do
          resource
          |> Ash.Query.limit(@rows)
          |> Ash.read(actor: Map.get(person, :user), tenant: Map.get(person, :organization_id))
          |> case do
            {:ok, rows} -> {:result, Enum.map(rows, &row(resource, &1))}
            {:error, _refused} -> {:error, "You may not read these."}
          end
        end

        defp row(resource, record) do
          for attribute <- Ash.Resource.Info.public_attributes(resource),
              into: %{"id" => to_string(record.id)},
              do: {Atom.to_string(attribute.name), plain(Map.get(record, attribute.name))}
        end

        defp plain(value) when is_binary(value) or is_number(value) or is_boolean(value) or is_nil(value),
          do: value

        defp plain(value) when is_atom(value), do: Atom.to_string(value)
        defp plain(value) when is_list(value), do: Enum.map(value, &plain/1)

        defp plain(value) do
          if String.Chars.impl_for(value), do: to_string(value), else: inspect(value)
        end

        defp read_tool(resource) do
          %{
            "name" => "list_" <> table(resource),
            "description" =>
              "The #{entity(resource)} records the person may read, up to #{@rows}, each with its id.",
            "input_schema" => %{"type" => "object", "properties" => %{}}
          }
        end

        defp operation_tool(operation) do
          inputs = if operation.kind in [:update, :destroy], do: ["id" | operation.inputs], else: operation.inputs

          %{
            "name" => Atom.to_string(operation.slug),
            "description" =>
              "Proposes to #{operation.kind} a #{entity(operation.entity)}. Nothing changes until " <>
                "the person confirms it in the chat." <>
                if("id" in inputs, do: " `id` is the record's id from a list tool.", else: ""),
            "input_schema" => %{
              "type" => "object",
              "properties" => Map.new(inputs, &{&1, %{"description" => &1}})
            }
          }
        end

        defp summary(operation, inputs) do
          values =
            inputs
            |> Map.drop(["id"])
            |> Enum.map_join(", ", fn {name, value} -> "#{name}: #{plain(value)}" end)

          "#{String.capitalize(Atom.to_string(operation.kind))} #{entity(operation.entity)}" <>
            if(values == "", do: "", else: " (#{values})")
        end

        defp readable do
          for resource <- Ash.Domain.Info.resources(@domain),
              Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource),
              Ash.Resource.Info.primary_action(resource, :read),
              do: resource
        end

        defp operations do
          if Code.ensure_loaded?(@operations) and function_exported?(@operations, :operations, 0),
            do: apply(@operations, :operations, []),
            else: []
        end

        defp signed_in?(person), do: match?(%{id: _}, Map.get(person, :user))

        defp table(resource), do: AshPostgres.DataLayer.Info.table(resource)

        defp entity(resource), do: resource |> Module.split() |> List.last()
      end
      '''
    end

    defp test do
      ~S'''
      defmodule MyAppWeb.AssistantTest do
        use ExUnit.Case, async: true

        test "the chat's own records are never a tool" do
          names = Enum.map(MyApp.Assistant.tools(%{user: %{id: "someone"}, visitor_id: "v"}), & &1["name"])
          refute "list_chat_conversations" in names
          refute "list_chat_messages" in names
        end

        test "a tool the application does not have is an error the model reads" do
          assert {:error, _} = MyApp.Assistant.run(%{user: nil}, "list_chat_messages", %{})
          assert {:error, _} = MyApp.Assistant.run(%{user: nil}, "drop_everything", %{})
        end
      end
      '''
    end
  end
end
