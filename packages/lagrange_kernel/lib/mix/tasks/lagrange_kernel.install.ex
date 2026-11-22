if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.LagrangeKernel.Install do
    use Boundary, classify_to: Lagrange.Platform.Release
    @example "mix igniter.new my_product --install lagrange_kernel"
    @moduledoc """
    Makes the project a starter product (`platform/FR-065`, `platform/FR-074`):
    the product declaration, the platform boot, a repo, the `Note` resource
    and the `summarize` pipeline with one role, its migration and tests that
    drive the pipeline with the model-access fake. Its files are
    `Lagrange.Platform.Starter.files/2`.

    In an existing project it edits rather than replaces: `mix.exs` gains
    the missing dependencies, `mod`, `elixirc_paths`, the `precommit` and
    `prepush` aliases and, when it declares none, a release with the steps of
    `Lagrange.Platform.Release.Steps` (`deployment/FR-517`); a release that
    lacks one of those steps is left as it is and named in a notice; an existing config
    file gains each key it does not set; `.formatter.exs` imports the Ash
    and Ecto rules; a stock `README.md` or `test/test_helper.exs` is
    replaced; every other file is written only when absent.

    `--packages DIR` takes the framework's packages by path from `DIR`, a
    checkout's `packages` directory relative to the project, instead of
    from Hex, through a private `lagrange/1` in `mix.exs` that reads
    `LAGRANGE_PATH` first (`platform/FR-079`).

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Writes a starter product, or adds the starter to an existing project"

    use Igniter.Mix.Task

    alias Igniter.Code.Common
    alias Igniter.Code.Function
    alias Igniter.Project.MixProject

    @formatter_deps [:ash, :ash_postgres, :ecto, :ecto_sql]
    @edited ["mix.exs", ".formatter.exs", "README.md", "test/test_helper.exs"]
    @release_steps ["strip_seeds", "write_commit"]

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange, example: @example, schema: [packages: :string]}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = igniter |> Igniter.Project.Application.app_name() |> to_string()

      {edited, files} =
        app
        |> Lagrange.Platform.Starter.files(packages: igniter.args.options[:packages])
        |> Map.split(@edited)

      igniter
      |> mix_project(app, edited["mix.exs"])
      |> formatter(edited[".formatter.exs"])
      |> stock(
        "README.md",
        edited["README.md"],
        &String.contains?(&1, "**TODO: Add description**")
      )
      |> stock(
        "test/test_helper.exs",
        edited["test/test_helper.exs"],
        &(String.trim(&1) == "ExUnit.start()")
      )
      |> then(&Enum.reduce(files, &1, fn {path, contents}, acc -> write(acc, path, contents) end))
    end

    defp mix_project(igniter, app, template) do
      igniter
      |> MixProject.update(:application, [:mod], fn
        nil -> {:ok, {:code, Sourceror.parse_string!("{#{Macro.camelize(app)}.Application, []}")}}
        zipper -> {:ok, zipper}
      end)
      |> MixProject.update(:project, [:elixirc_paths], fn
        nil -> {:ok, {:code, Sourceror.parse_string!("elixirc_paths(Mix.env())")}}
        zipper -> {:ok, zipper}
      end)
      |> Igniter.update_elixir_file("mix.exs", &elixirc_paths/1)
      |> Igniter.update_elixir_file("mix.exs", &lagrange_function(&1, template))
      |> gate_alias(:precommit)
      |> gate_alias(:prepush)
      |> add_deps(template)
      |> release(template)
    end

    defp release(igniter, template) do
      {:ok, releases} =
        with {:ok, module} <-
               template
               |> Sourceror.parse_string!()
               |> Sourceror.Zipper.zip()
               |> Igniter.Code.Module.move_to_module_using(Mix.Project),
             {:ok, project} <- Function.move_to_def(module, :project, 0) do
          project |> Sourceror.Zipper.rightmost() |> Igniter.Code.Keyword.get_key(:releases)
        end

      igniter
      |> MixProject.update(:project, [:releases], fn
        nil -> {:ok, {:code, releases.node}}
        zipper -> {:ok, zipper}
      end)
      |> release_notices()
    end

    defp release_notices(igniter) do
      mix = igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)

      for step <- @release_steps,
          not String.contains?(mix, "Release.Steps.#{step}/1"),
          reduce: igniter do
        igniter ->
          Igniter.add_notice(
            igniter,
            "mix.exs declares a release without &Lagrange.Platform.Release.Steps.#{step}/1; " <>
              "add it to the release's steps: [:assemble, " <>
              "&Lagrange.Platform.Release.Steps.strip_seeds/1, " <>
              "&Lagrange.Platform.Release.Steps.write_commit/1] (deployment/FR-517)"
          )
      end
    end

    defp gate_alias(igniter, gate) do
      igniter
      |> Igniter.Project.TaskAliases.add_alias(gate, ["gatehouse.run #{gate}"])
      |> MixProject.update(:cli, [:preferred_envs, gate], fn
        nil -> {:ok, {:code, :test}}
        zipper -> {:ok, zipper}
      end)
    end

    defp elixirc_paths(zipper) do
      with {:ok, module} <- Igniter.Code.Module.move_to_module_using(zipper, Mix.Project),
           :error <- Function.move_to_defp(module, :elixirc_paths, 1) do
        {:ok,
         module
         |> Common.add_code(quote(do: defp(elixirc_paths(:test), do: ["lib", "test/support"])))
         |> Common.add_code(quote(do: defp(elixirc_paths(_env), do: ["lib"])))}
      else
        _present -> {:ok, zipper}
      end
    end

    defp lagrange_function(zipper, template) do
      with {:ok, module} <- Igniter.Code.Module.move_to_module_using(zipper, Mix.Project),
           :error <- Function.move_to_defp(module, :lagrange, 1),
           {:ok, template} <-
             template
             |> Sourceror.parse_string!()
             |> Sourceror.Zipper.zip()
             |> Igniter.Code.Module.move_to_module_using(Mix.Project),
           %Sourceror.Zipper{node: function} <-
             Sourceror.Zipper.find(template, &match?({:defp, _, [{:lagrange, _, [_]} | _]}, &1)) do
        {:ok, Common.add_code(module, function)}
      else
        _present_or_hex -> {:ok, zipper}
      end
    end

    defp add_deps(igniter, template) do
      missing =
        for entry <-
              deps_list(Sourceror.Zipper.zip(Sourceror.parse_string!(template))).node
              |> elements(),
            Igniter.Project.Deps.get_dep(igniter, dep_name(entry)) == {:ok, nil},
            do: entry

      if missing == [],
        do: igniter,
        else: Igniter.update_elixir_file(igniter, "mix.exs", &append_deps(&1, missing))
    end

    defp deps_list(zipper) do
      with {:ok, zipper} <- Igniter.Code.Module.move_to_module_using(zipper, Mix.Project),
           {:ok, zipper} <- Function.move_to_defp(zipper, :deps, 0),
           zipper = Sourceror.Zipper.rightmost(zipper),
           true <- Igniter.Code.List.list?(zipper),
           do: zipper,
           else: (_ -> nil)
    end

    defp elements({:__block__, _, [list]}) when is_list(list), do: list
    defp elements(list) when is_list(list), do: list

    defp dep_name({:__block__, _, [{{:__block__, _, [name]}, _requirement}]}), do: name
    defp dep_name({:{}, _, [{:__block__, _, [name]} | _]}), do: name

    defp append_deps(zipper, entries) do
      case deps_list(zipper) do
        nil ->
          {:warning,
           "deps/0 in mix.exs does not end in a list; add " <>
             Enum.map_join(entries, " and ", &Sourceror.to_string/1) <> " to it by hand."}

        list ->
          Enum.reduce(entries, {:ok, list}, fn entry, {:ok, list} ->
            Igniter.Code.List.append_to_list(list, entry)
          end)
      end
    end

    defp formatter(igniter, template) do
      if Igniter.exists?(igniter, ".formatter.exs"),
        do: Enum.reduce(@formatter_deps, igniter, &Igniter.Project.Formatter.import_dep(&2, &1)),
        else: Igniter.create_new_file(igniter, ".formatter.exs", template)
    end

    defp stock(igniter, path, contents, stock?) do
      Igniter.create_or_update_file(igniter, path, contents, fn source ->
        if stock?.(Rewrite.Source.get(source, :content)),
          do: Rewrite.Source.update(source, :content, contents),
          else: source
      end)
    end

    defp write(igniter, "config/" <> name = path, contents) do
      if Igniter.exists?(igniter, path),
        do: configure(igniter, name, contents),
        else: Igniter.create_new_file(igniter, path, contents)
    end

    defp write(igniter, path, contents),
      do: Igniter.create_new_file(igniter, path, contents, on_exists: :skip)

    defp configure(igniter, name, contents) do
      path = "config/" <> name
      {:__block__, _, nodes} = Sourceror.parse_string!(contents)

      set =
        igniter
        |> top_level(path)
        |> Enum.flat_map(&(config_entries(&1, true) || []))
        |> MapSet.new(&Tuple.delete_at(&1, 2))

      Enum.reduce(nodes, igniter, fn node, igniter ->
        case config_entries(node, false) do
          nil ->
            append_absent(igniter, path, node)

          entries ->
            for {app, key, value} <- entries,
                not MapSet.member?(set, {app, key}),
                reduce: igniter do
              igniter ->
                Igniter.Project.Config.configure(igniter, name, app, key, {:code, value},
                  updater: &{:ok, &1}
                )
            end
        end
      end)
    end

    defp top_level(igniter, path) do
      igniter.rewrite
      |> Rewrite.source!(path)
      |> Rewrite.Source.get(:quoted)
      |> case do
        {:__block__, _, nodes} -> nodes
        node -> [node]
      end
    end

    defp config_entries({:import, _, [{:__aliases__, _, [:Config]}]}, _nested?), do: []

    defp config_entries({:config, _, [app, key, value]}, nested?) do
      with {:ok, app} <- literal(app), {:ok, key} <- literal(key) do
        case pairs(value) do
          nil -> [{app, [key], value}]
          pairs -> flatten(app, [key], pairs, nested?)
        end
      else
        :error -> nil
      end
    end

    defp config_entries({:config, _, [app, value]}, nested?) do
      with {:ok, app} <- literal(app),
           pairs when pairs != nil <- pairs(value),
           do: flatten(app, [], pairs, nested?),
           else: (_ -> nil)
    end

    defp config_entries(_node, _nested?), do: nil

    defp flatten(app, path, pairs, nested?) do
      Enum.flat_map(pairs, fn {key, value} ->
        inner =
          if nested? && pairs(value),
            do: flatten(app, path ++ [key], pairs(value), true),
            else: []

        [{app, path ++ [key], value} | inner]
      end)
    end

    defp pairs({:__block__, _, [list]}) when is_list(list), do: pairs(list)

    defp pairs([{{:__block__, _, [key]}, _value} | _] = list) when is_atom(key),
      do: for({{:__block__, _, [key]}, value} <- list, do: {key, value})

    defp pairs(_node), do: nil

    defp literal({:__block__, _, [atom]}) when is_atom(atom), do: {:ok, atom}

    defp literal({:__aliases__, _, parts}),
      do: if(Enum.all?(parts, &is_atom/1), do: {:ok, Module.concat(parts)}, else: :error)

    defp literal(_node), do: :error

    defp append_absent(igniter, path, node) do
      code = Sourceror.to_string(node)

      if Enum.any?(top_level(igniter, path), &(Sourceror.to_string(&1) == code)),
        do: igniter,
        else: Igniter.update_elixir_file(igniter, path, &{:ok, Common.add_code(&1, code)})
    end
  end
end
