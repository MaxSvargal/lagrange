if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Bind.Operation do
    use Boundary, classify_to: LagrangeGen

    @example "mix lagrange_gen.bind.operation create_task --template lib/my_app_web/components/design/home/main.html.heex --form 1"
    @moduledoc """
    Binds a drawn form to an operation `lagrange_gen.gen.operation` made
    (`platform/FR-311`): the form submits the operation, each input it
    matches by name, label or type is named after the operation's input, an
    update or a delete carries the row's id, and the refusal shows above the
    form. Every other byte of the template stays as drawn. An input or input
    of the operation left unmatched is reported with its line. Writes the
    operation's test when it has none.

    `--form N` picks the template's Nth form; with one form it can be left
    out, and with several and none given the forms are listed and nothing
    is bound.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Binds a drawn form to an operation"

    use Igniter.Mix.Task

    alias LagrangeGen.Bind

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :lagrange_gen,
        example: @example,
        positional: [:operation],
        schema: [template: :string, form: :integer],
        required: [:template]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      slug = Macro.underscore(igniter.args.positional.operation)
      path = igniter.args.options[:template]
      igniter = Igniter.include_existing_file(igniter, path)

      with {:ok, template} <- content(igniter, path),
           {:ok, operation} <- operation(igniter, slug),
           base = LagrangeGen.page_base(igniter, page(path)),
           {:ok, bound, notices} <-
             Bind.operation(template, operation, base, igniter.args.options[:form]) do
        igniter
        |> Igniter.update_file(path, &Rewrite.Source.update(&1, :content, bound))
        |> then(
          &Enum.reduce(notices, &1, fn notice, igniter -> Igniter.add_notice(igniter, notice) end)
        )
        |> LagrangeGen.create_module(
          LagrangeGen.operation_test(igniter, slug),
          LagrangeGen.OperationTest.source(LagrangeGen.names(igniter), base, operation),
          :test
        )
      else
        {:error, issue} -> Igniter.add_issue(igniter, issue)
      end
    end

    defp content(igniter, path) do
      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} -> {:ok, Rewrite.Source.get(source, :content)}
        _missing -> {:error, "#{path} does not exist"}
      end
    end

    defp operation(igniter, slug) do
      path = LagrangeGen.web_dir(igniter) <> "/operations.ex"
      igniter = Igniter.include_existing_file(igniter, path)

      with {:ok, source} <- content(igniter, path),
           [_entry, entity, kind, inputs] <-
             Regex.run(
               ~r/%\{slug: :#{slug}, entity: ([\w.]+), kind: :(\w+), inputs: (\[[^\]]*\])/,
               source
             ) do
        entity = entity |> String.split(".") |> List.last()
        planned = planned(igniter, slug, entity)

        {:ok,
         %{
           slug: slug,
           kind: String.to_existing_atom(kind),
           entity: entity,
           inputs: inputs |> Code.string_to_quoted!() |> Enum.map(&to_string/1),
           types: planned.types,
           scope: planned.scope
         }}
      else
        {:error, _missing} = error ->
          error

        nil ->
          {:error, "#{path} lists no operation #{slug}; add it with lagrange_gen.gen.operation"}
      end
    end

    defp planned(igniter, slug, entity) do
      igniter = Igniter.include_existing_file(igniter, LagrangeGen.Plan.path())

      plan =
        case Rewrite.source(igniter.rewrite, LagrangeGen.Plan.path()) do
          {:ok, source} -> LagrangeGen.Plan.decode!(Rewrite.Source.get(source, :content))
          _none -> LagrangeGen.Plan.new(%{})
        end

      name = Enum.find_value(plan.operations, entity, &(&1["slug"] == slug && &1["entity"]))
      found = Enum.find(plan.entities, %{}, &(&1["name"] == name))

      %{
        types: Map.new(Map.get(found, "fields", []), &{&1["name"], &1["type"]}),
        scope: LagrangeGen.Plan.scope(found)
      }
    end

    defp page(path) do
      slug =
        case Regex.run(~r{/(?:components/design/([^/]+)/|page_html/([^/.]+)\.)}, path) do
          [_match, design] -> design
          [_match, "", page] -> page
          nil -> "home"
        end

      if slug == "home", do: "/", else: "/" <> String.replace(slug, "_", "-")
    end
  end
end
