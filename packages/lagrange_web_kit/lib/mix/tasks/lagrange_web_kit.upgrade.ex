if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeWebKit.Upgrade do
    use Boundary, classify_to: LagrangeWebKit
    @example "mix lagrange_web_kit.upgrade 328cb37c 5313d8e7"
    @moduledoc """
    Names each product call of the removed
    `LagrangeWeb.Shell.Canvas.AgentCursors.agent_cursors/1` by file and line
    (`platform/FR-101`), and rewrites the kit's `axonn:*` events, `x-axonn-*`
    headers and the `/_axonn/serving` health path to the platform's names
    (`web-shell/FR-417`), and names each reference to the removed organization,
    invitation and export pages (`web-shell/FR-410`), and wires
    `mix lagrange_web_kit.sources` into each `app.css`, `.gitignore` and the
    asset aliases (`platform/FR-321`). `mix lagrange.upgrade` runs it.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Upgrades a product across the web kit's removals"

    use Igniter.Mix.Task

    alias Lagrange.Product.Upgrade
    alias Sourceror.Zipper

    @agent_cursors {Module.concat(["LagrangeWeb.Shell.Canvas.AgentCursors"]), :agent_cursors, 1}
    @agent_cursors_answer "the web kit no longer ships it; copy the component into the product"
    @product_pages [
      LagrangeWeb.OrganizationController,
      LagrangeWeb.OrganizationHTML,
      LagrangeWeb.InvitationController,
      LagrangeWeb.ExportController
    ]
    @product_pages_answer "the web kit no longer serves /organizations, /invitations/:id or " <>
                            "/exports/:token; serve them in the product on " <>
                            "LagrangeWeb.SessionBinding and drop them from lagrange_routes(except:)"
    @kit_names_ref "62bbfd9a"
    @events ~w(client-state show-modal close-dialog show-popover layer new-version)
    @headers ~w(scope-error binding-error join-error organization-error document)
    @sources ~r{(?:^|/)(?:lib|assets|dev|test)/}
    @serving_sources ~r{(?:^|/)(?:test/|ops/caddy/)}
    @skipped ~r{(?:^|/)(?:deps|node_modules|_build)/}
    @sources_ref "f7f6ed7b"
    @sources_task "lagrange_web_kit.sources"
    @sources_import ~s(@import "./lagrange_sources.css";)
    @sources_ignore "**/assets/css/lagrange_sources.css"
    @asset_aliases [:"assets.setup", :"assets.build", :"assets.deploy"]
    @projects Path.join(["{.,apps", "*}"])

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange, example: @example, positional: [:from, :to]}

    @impl Igniter.Mix.Task
    def supports_umbrella?, do: true

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      %{from: from, to: to} = igniter.args.positional

      Upgrade.run(
        igniter,
        from,
        to,
        [
          {"328cb37c", &Upgrade.notice_calls(&1, @agent_cursors, @agent_cursors_answer),
           covers: [
             "module LagrangeWeb.Shell.Canvas.AgentCursors",
             "fun LagrangeWeb.Shell.Canvas.AgentCursors.agent_cursors/1"
           ]},
          {@kit_names_ref, &rename_kit_names/1},
          {"71a13507", &Upgrade.notice_modules(&1, @product_pages, @product_pages_answer),
           covers: [
             "module LagrangeWeb.ExportController",
             "module LagrangeWeb.InvitationController",
             "fun LagrangeWeb.InvitationController.accept/2",
             "fun LagrangeWeb.InvitationController.show/2",
             "module LagrangeWeb.OrganizationController",
             "fun LagrangeWeb.OrganizationController.bind/2",
             "fun LagrangeWeb.OrganizationController.create/2",
             "fun LagrangeWeb.OrganizationController.index/2",
             "module LagrangeWeb.OrganizationHTML",
             "fun LagrangeWeb.OrganizationHTML.create_organization_form/1",
             "fun LagrangeWeb.OrganizationHTML.creation_error_message/1",
             "fun LagrangeWeb.OrganizationHTML.refusal_message/1"
           ]},
          {@sources_ref, &wire_sources/1}
        ],
        Lagrange.Env.get("LAGRANGE_PATH")
      )
    end

    defp rename_kit_names(igniter) do
      names = [
        {~r/\baxonn:(#{Enum.join(@events, "|")})(?![\w-])/, "lagrange:\\1"},
        {~r/\bx-axonn-(#{Enum.join(@headers, "|")})(?![\w-])/, "x-lagrange-\\1"}
      ]

      serving = [{~r{/_axonn/serving(?![\w-])}, "/_lagrange/serving"}]

      for path <- candidates(igniter),
          not Regex.match?(@skipped, path),
          rewrites = rewrites(path, names, serving),
          rewrites != [],
          reduce: igniter do
        igniter ->
          Igniter.update_file(igniter, path, fn source ->
            Rewrite.Source.update(source, :content, fn content ->
              Enum.reduce(rewrites, content, fn {pattern, to}, acc ->
                Regex.replace(pattern, acc, to)
              end)
            end)
          end)
      end
    end

    defp wire_sources(igniter) do
      case files(
             igniter,
             ~r{^(?:apps/[^/]+/)?assets/css/app\.css$},
             Path.join(@projects, "assets/css/app.css")
           ) do
        [] ->
          igniter

        stylesheets ->
          igniter
          |> import_sources(stylesheets)
          |> Igniter.create_or_update_file(".gitignore", @sources_ignore <> "\n", fn source ->
            Rewrite.Source.update(source, :content, &ignore_sources/1)
          end)
          |> alias_sources()
      end
    end

    defp import_sources(igniter, stylesheets) do
      for path <- stylesheets, reduce: igniter do
        igniter ->
          Igniter.update_file(igniter, path, fn source ->
            Rewrite.Source.update(source, :content, &add_import/1)
          end)
      end
    end

    defp add_import(css) do
      if String.contains?(css, "lagrange_sources.css") do
        css
      else
        lines = String.split(css, "\n")

        at =
          lines
          |> Enum.with_index(1)
          |> Enum.filter(fn {line, _index} -> String.starts_with?(line, "@import") end)
          |> List.last({nil, 0})
          |> elem(1)

        lines |> List.insert_at(at, @sources_import) |> Enum.join("\n")
      end
    end

    defp ignore_sources(ignore) do
      cond do
        ignore |> String.split("\n") |> Enum.member?(@sources_ignore) -> ignore
        ignore == "" or String.ends_with?(ignore, "\n") -> ignore <> @sources_ignore <> "\n"
        true -> ignore <> "\n" <> @sources_ignore <> "\n"
      end
    end

    defp alias_sources(igniter) do
      for path <- files(igniter, ~r{^(?:apps/[^/]+/)?mix\.exs$}, Path.join(@projects, "mix.exs")),
          reduce: igniter do
        igniter ->
          Igniter.update_elixir_file(
            igniter,
            path,
            &{:ok, Zipper.traverse(&1, fn zipper -> alias_source(zipper) end)}
          )
      end
    end

    defp alias_source(
           %Zipper{node: {{:__block__, _, [name]}, {:__block__, meta, [steps]}}} = zipper
         )
         when name in @asset_aliases and is_list(steps) do
      if Enum.any?(steps, &(step_name(&1) == @sources_task)) do
        zipper
      else
        case Enum.find_index(steps, &(step_name(&1) =~ ~r/^tailwind(?:[\s.]|$)/)) do
          nil ->
            zipper

          index ->
            {key, _value} = zipper.node
            sources = {:__block__, [delimiter: "\""], [@sources_task]}

            Zipper.replace(
              zipper,
              {key, {:__block__, meta, [List.insert_at(steps, index, sources)]}}
            )
        end
      end
    end

    defp alias_source(zipper), do: zipper

    defp step_name({:__block__, _, [name]}) when is_binary(name), do: name
    defp step_name(_node), do: ""

    defp files(igniter, pattern, glob) do
      if igniter.assigns[:test_mode?] do
        igniter.assigns[:test_files]
        |> Map.keys()
        |> Enum.filter(&Regex.match?(pattern, &1))
        |> Enum.sort()
      else
        glob
        |> Path.wildcard()
        |> Enum.map(&Path.relative_to_cwd/1)
        |> Enum.filter(&File.regular?/1)
      end
    end

    defp rewrites(path, names, serving) do
      if(Regex.match?(@sources, path), do: names, else: []) ++
        if Regex.match?(@serving_sources, path), do: serving, else: []
    end

    defp candidates(igniter) do
      if igniter.assigns[:test_mode?] do
        igniter.assigns[:test_files] |> Map.keys() |> Enum.sort()
      else
        ["." | Map.values(Mix.Project.apps_paths() || %{})]
        |> Enum.flat_map(fn root ->
          root
          |> Path.join("{lib,assets,dev,test}/**/*.{ex,exs,heex,eex,js,mjs,ts,jsx,tsx}")
          |> Path.wildcard()
          |> Enum.map(&Path.relative_to_cwd/1)
        end)
        |> Enum.concat(Path.wildcard("ops/caddy/**/*"))
        |> Enum.filter(&File.regular?/1)
        |> Enum.uniq()
      end
    end
  end
end
