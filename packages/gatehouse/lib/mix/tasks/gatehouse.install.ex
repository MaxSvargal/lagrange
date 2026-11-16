if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.Gatehouse.Install do
    use Boundary, classify_to: Gatehouse
    @example "mix igniter.install gatehouse"
    @moduledoc """
    Gives a Mix project its gates: a `.gatehouse.exs` whose `graph:` names
    `lib/<app>`, whose `readonly:` holds itself (`verification/FR-1003`) and
    whose `precommit` runs the graph and read-only steps, the `precommit`,
    `prepush` and `fix` aliases in the `test` environment, a
    `.gitattributes` line for each bookkeeping glob, and the merge driver and
    git hooks (`testing/FR-1002`) set in this clone and by `mix setup`. Its
    `gatehouse.githooks` run, after the aliases are written, warns about a gate
    alias that still records no pass (`testing/FR-1228`). With
    `gatehouse_openspec` a dependency, `.claude/settings.json` enables its
    plugin (`testing/FR-1137`), and the report names an enabled `elixir@` plugin,
    whose own pre-commit hook runs beside it, leaving it enabled. Run it again
    freely; a `.gatehouse.exs` already there stays as it is, and so does a
    plugin entry.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs the gates into a Mix project"

    use Igniter.Mix.Task

    alias Gatehouse.Bookkeeping
    alias Gatehouse.Bookkeeping.Attributes

    @settings ".claude/settings.json"
    @plugin "gatehouse-openspec@gatehouse"
    @marketplace %{"source" => %{"source" => "github", "repo" => "GravitinoUp/lagrange"}}

    @gates [precommit: "gatehouse.run precommit", prepush: "gatehouse.run prepush"]

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :gatehouse,
        example: @example,
        only: [:dev, :test],
        dep_opts: [runtime: false]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      igniter
      |> then(
        &if Igniter.exists?(&1, ".gatehouse.exs"),
          do: &1,
          else: Igniter.create_new_file(&1, ".gatehouse.exs", config(&1))
      )
      |> then(&Enum.reduce(@gates, &1, fn gate, acc -> gate_alias(acc, gate) end))
      |> Igniter.Project.TaskAliases.add_alias(:fix, ["gatehouse.fix"])
      |> Igniter.Project.MixProject.update(:cli, [:preferred_envs, :fix], fn
        nil -> {:ok, {:code, :test}}
        zipper -> {:ok, zipper}
      end)
      |> Igniter.Project.TaskAliases.add_alias(:setup, ["deps.get"])
      |> Igniter.Project.TaskAliases.add_alias(:setup, "gatehouse.merge_driver",
        if_exists: :append
      )
      |> Igniter.Project.TaskAliases.add_alias(:setup, "gatehouse.githooks", if_exists: :append)
      |> attributes()
      |> plugin()
      |> Igniter.add_task("gatehouse.merge_driver")
      |> Igniter.add_task("gatehouse.githooks")
      |> Igniter.add_notice(
        "`mix precommit` and `mix prepush` now run the gates in .gatehouse.exs. " <>
          "A `precommit` alias that ran the tests was replaced: `test.affected` runs them on prepush."
      )
    end

    defp config(igniter) do
      app = Igniter.Project.Application.app_name(igniter)
      namespace = Igniter.Project.Module.module_name_prefix(igniter)

      """
      [
        gates: [
          precommit: #{inspect(Gatehouse.Steps.defaults(:precommit) ++ [:graph, :readonly])},
          prepush: #{inspect(Gatehouse.Steps.defaults(:prepush))}
        ],
        readonly: [".gatehouse.exs"],
        graph: [root: #{inspect("lib/#{app}")}, namespace: #{inspect(namespace)}],
        tests: [
          sources: ["lib/**/*.ex"],
          tests: ["test/**/*_test.exs"],
          globals: ["config/*.exs", "mix.lock"]
        ],
        bookkeeping: [kinds: #{inspect(Bookkeeping.default_kinds())}]
      ]
      """
    end

    defp gate_alias(igniter, {name, task}) do
      igniter
      |> Igniter.Project.TaskAliases.add_alias(name, [task])
      |> Igniter.Project.TaskAliases.modify_existing_alias(name, fn zipper ->
        {:ok, Igniter.Code.Common.replace_code(zipper, inspect([task]))}
      end)
      |> Igniter.Project.MixProject.update(:cli, [:preferred_envs, name], fn
        nil -> {:ok, {:code, :test}}
        _zipper -> {:ok, {:code, :test}}
      end)
    end

    defp attributes(igniter) do
      lines = igniter |> kinds() |> Attributes.lines()

      Igniter.create_or_update_file(
        igniter,
        ".gitattributes",
        Enum.join(lines, "\n") <> "\n",
        &add_lines(&1, lines)
      )
    end

    defp kinds(igniter) do
      igniter = Igniter.include_existing_file(igniter, ".gatehouse.exs")
      {:ok, source} = Rewrite.source(igniter.rewrite, ".gatehouse.exs")
      {config, _binding} = Code.eval_string(Rewrite.Source.get(source, :content))
      get_in(config, [:bookkeeping, :kinds]) || Bookkeeping.default_kinds()
    end

    defp plugin(igniter) do
      if Igniter.Project.Deps.has_dep?(igniter, :gatehouse_openspec) do
        igniter
        |> Igniter.create_or_update_file(@settings, encode(enable(%{})), &enable_in/1)
        |> name_overlapping_plugins()
      else
        igniter
      end
    end

    # The elixir plugin's own pre-commit hook runs beside this plugin's gate; the
    # report names it and leaves the choice to the owner.
    defp name_overlapping_plugins(igniter) do
      {:ok, source} = Rewrite.source(igniter.rewrite, @settings)
      enabled = Jason.decode!(Rewrite.Source.get(source, :content))["enabledPlugins"] || %{}

      for {"elixir@" <> _ = name, true} <- enabled, reduce: igniter do
        igniter ->
          Igniter.add_notice(
            igniter,
            "#{@settings} enables #{name}, whose own pre-commit hook also runs on each git commit beside the gatehouse-openspec gate; it stays enabled. Set it to false there if the two overlap."
          )
      end
    end

    defp enable_in(source) do
      settings = Jason.decode!(Rewrite.Source.get(source, :content))

      case enable(settings) do
        ^settings -> source
        enabled -> Rewrite.Source.update(source, :content, encode(enabled))
      end
    end

    defp enable(settings) do
      settings
      |> Map.update("enabledPlugins", %{@plugin => true}, &Map.put_new(&1, @plugin, true))
      |> Map.update(
        "extraKnownMarketplaces",
        %{"gatehouse" => @marketplace},
        &Map.put_new(&1, "gatehouse", @marketplace)
      )
    end

    defp encode(settings), do: Jason.encode!(settings, pretty: true) <> "\n"

    defp add_lines(source, lines) do
      content = Rewrite.Source.get(source, :content)

      case lines -- String.split(content, "\n") do
        [] ->
          source

        missing ->
          Rewrite.Source.update(
            source,
            :content,
            String.trim_trailing(content) <> "\n" <> Enum.join(missing, "\n") <> "\n"
          )
      end
    end
  end
end
