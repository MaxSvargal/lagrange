if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Operation do
    use Boundary, classify_to: LagrangeGen

    @example "mix lagrange_gen.gen.operation rename_task --entity Task --kind update --inputs title --page /"
    @moduledoc """
    Adds an operation a visitor submits from a page: its clause in
    `<App>Web.Operations`, a form component placed on the page, and a test
    that submits it filled, with each required input blank, and (for an update
    or a delete) aimed at another visitor's row.

    A refusal stays on the page with the visitor's values and one sentence per
    field. An update or a delete reaches only the visitor's own rows.

    `--kind` is `create`, `update` or `delete`. `--page` defaults to `/`.
    The form submits the way its page is served: a page the router hands
    the page controller posts, a LiveView page submits over the socket.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds an operation, its form and its test"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :lagrange_gen,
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
      entity = LagrangeGen.camelize(options[:entity])

      operation = %{
        slug: LagrangeGen.identifier!(Macro.underscore(igniter.args.positional.operation)),
        kind: kind(options[:kind]),
        entity: entity,
        resource: LagrangeGen.resource(igniter, entity),
        table: LagrangeApp.Naming.table(entity),
        inputs: if(options[:kind] == "delete", do: [], else: options[:inputs]),
        page: "/" <> String.trim(options[:page], "/")
      }

      web = LagrangeGen.web(igniter)
      dir = LagrangeGen.web_dir(igniter)
      base = LagrangeGen.page_base(igniter, operation.page)

      igniter
      |> LagrangeGen.Operations.ensure()
      |> LagrangeGen.Operations.add(operation)
      |> LagrangeGen.PageData.ensure_records(operation)
      |> serve(base, dir, operation)
      |> LagrangeGen.create_module(
        LagrangeGen.Forms.style_module(web),
        LagrangeGen.Forms.style(web)
      )
      |> LagrangeGen.create_module(
        LagrangeGen.Forms.module(web, operation),
        LagrangeGen.Forms.component(web, base, operation)
      )
      |> mount(dir, web, operation)
      |> LagrangeGen.Samples.ensure()
      |> LagrangeGen.create_module(
        LagrangeGen.operation_test(igniter, operation.slug),
        LagrangeGen.OperationTest.source(LagrangeGen.names(igniter), base, operation),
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

      case LagrangeGen.Mounts.placed(sources, web, [operation]) do
        {placed, []} ->
          Enum.reduce(placed, igniter, fn {path, content}, igniter ->
            Igniter.update_file(igniter, path, &Rewrite.Source.update(&1, :content, content))
          end)

        {_none, _unmounted} ->
          Igniter.add_notice(
            igniter,
            "#{LagrangeGen.Mounts.template(dir, operation)} does not exist; add " <>
              "#{inspect(LagrangeGen.Forms.module(web, operation))}.form where it belongs."
          )
      end
    end

    # ⚠️ Igniter's test mode matches a glob against expanded paths.
    defp glob(igniter, pattern),
      do: if(igniter.assigns[:test_mode?], do: Path.expand(pattern), else: pattern)

    defp kind(kind) when kind in ~w(create update delete), do: String.to_atom(kind)
    defp kind(other), do: Mix.raise("--kind is create, update or delete, not #{inspect(other)}")

    defp serve(igniter, :app, _dir, _operation), do: igniter

    defp serve(igniter, :site, dir, %{slug: slug}) do
      igniter
      |> LagrangeGen.insert(
        dir <> "/controllers/page_controller.ex",
        "def #{slug}(conn, params)",
        ~r/^  defp page\(conn, page\)/m,
        "  def #{slug}(conn, params), do: submitted(conn, :#{slug}, params)\n\n  defp page(conn, page)"
      )
      |> LagrangeGen.browser_routes(
        ~s(post "#{LagrangeApp.Naming.operation_path(slug)}"),
        ~s(post "#{LagrangeApp.Naming.operation_path(slug)}", PageController, :#{slug})
      )
    end
  end
end
