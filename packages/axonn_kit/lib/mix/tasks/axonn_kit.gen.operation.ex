if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnKit.Gen.Operation do
    @example "mix axonn_kit.gen.operation rename_task --entity Task --kind update --inputs title --page /"
    @moduledoc """
    Adds an operation a visitor submits from a page: its clause in
    `<App>Web.Operations`, a form component placed on the page, and a test
    that submits it filled, with each required input blank, and (for an update
    or a delete) aimed at another visitor's row.

    A refusal stays on the page with the visitor's values and one sentence per
    field. An update or a delete reaches only the visitor's own rows.

    `--kind` is `create`, `update` or `delete`. `--page` defaults to `/`.
    The form submits the way its page is served: a page the router hands
    the page controller posts, a LiveView page submits over the socket
    (`design/FR-369`).

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds an operation, its form and its test"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :axonn_kit,
        example: @example,
        positional: [:operation],
        schema: [entity: :string, kind: :string, inputs: :csv, page: :string],
        defaults: [kind: "create", inputs: [], page: "/"],
        required: [:entity]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      options = igniter.args.options
      entity = AxonnKit.camelize(options[:entity])

      operation = %{
        slug: AxonnKit.identifier!(Macro.underscore(igniter.args.positional.operation)),
        kind: kind(options[:kind]),
        entity: entity,
        resource: AxonnKit.resource(igniter, entity),
        table: AxonnKit.Naming.table(entity),
        inputs: if(options[:kind] == "delete", do: [], else: options[:inputs]),
        page: "/" <> String.trim(options[:page], "/")
      }

      web = AxonnKit.web(igniter)
      dir = AxonnKit.web_dir(igniter)
      base = AxonnKit.page_base(igniter, operation.page)

      igniter
      |> AxonnKit.Operations.ensure()
      |> AxonnKit.Operations.add(operation)
      |> AxonnKit.PageData.ensure_records(operation)
      |> serve(base, dir, operation)
      |> AxonnKit.create_module(
        AxonnKit.Forms.module(web, operation),
        AxonnKit.Forms.component(web, base, operation)
      )
      |> mount(dir, web, operation)
      |> AxonnKit.Samples.ensure()
      |> AxonnKit.create_module(
        Module.concat([web, Operations, AxonnKit.camelize(operation.slug) <> "Test"]),
        AxonnKit.OperationTest.source(AxonnKit.names(igniter), base, operation),
        :test
      )
    end

    defp mount(igniter, dir, web, operation) do
      igniter =
        Enum.reduce(~w(ex heex), igniter, fn extension, igniter ->
          Igniter.include_glob(igniter, glob(igniter, "#{dir}/**/*.#{extension}"))
        end)

      sources =
        for source <- Rewrite.sources(igniter.rewrite),
            String.starts_with?(source.path, dir <> "/"),
            into: %{},
            do: {source.path, Rewrite.Source.get(source, :content)}

      case AxonnKit.Mounts.placed(sources, web, [operation]) do
        {placed, []} ->
          Enum.reduce(placed, igniter, fn {path, content}, igniter ->
            Igniter.update_file(igniter, path, &Rewrite.Source.update(&1, :content, content))
          end)

        {_none, _unmounted} ->
          Igniter.add_notice(
            igniter,
            "#{AxonnKit.Mounts.template(dir, operation)} does not exist; add " <>
              "#{inspect(AxonnKit.Forms.module(web, operation))}.form where it belongs."
          )
      end
    end

    # Igniter's test mode matches a glob against expanded paths.
    defp glob(igniter, pattern),
      do: if(igniter.assigns[:test_mode?], do: Path.expand(pattern), else: pattern)

    defp kind(kind) when kind in ~w(create update delete), do: String.to_atom(kind)
    defp kind(other), do: Mix.raise("--kind is create, update or delete, not #{inspect(other)}")

    defp serve(igniter, :app, _dir, _operation), do: igniter

    defp serve(igniter, :site, dir, %{slug: slug}) do
      igniter
      |> AxonnKit.insert(
        dir <> "/controllers/page_controller.ex",
        "def #{slug}(conn, params)",
        ~r/^  defp page\(conn, page\)/m,
        "  def #{slug}(conn, params), do: submitted(conn, :#{slug}, params)\n\n  defp page(conn, page)"
      )
      |> AxonnKit.browser_routes(
        ~s(post "#{AxonnKit.Naming.operation_path(slug)}"),
        ~s(post "#{AxonnKit.Naming.operation_path(slug)}", PageController, :#{slug})
      )
    end
  end
end
