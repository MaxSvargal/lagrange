if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade.Layout do
    @moduledoc """
    Moves a product off `lagrange.exs` (`platform/FR-079`). Each evaluation
    of it in any source file becomes the inline expression in `mix.exs`, a
    config file, a root `.exs` script or a project that does not reach
    `lagrange_kernel`, and `Lagrange.Product.framework_root/0` elsewhere. A
    list naming the file drops it, and `@lagrange` folds into `lagrange/1`.
    A config file's package config imports go; of the keys they gave the
    product, the product-owned ones it does not set itself are written into
    it, or into the environment's file where only some environments had
    them. A test helper's package migration list becomes
    `LagrangeTestKit.migration_paths/0`, and the file goes unless a source
    still names it, which the upgrade reports.
    """

    @migrations ~r/lagrange_\w+\/(?:priv\/repo|dev\/standalone)|packages\[:lagrange_\w+\]|dev\/standalone\/migrations/
    @own_migrations ~s|LagrangeTestKit.migration_paths() ++ [Path.expand("../priv/repo/migrations", __DIR__)]|
    @envs [:dev, :test, :prod]
    @product_owned [
      {:ash, :default_string_length_count},
      {:ash_oban, :pro?},
      {:swoosh, :api_client},
      {:logger, :level},
      {:bcrypt_elixir, :log_rounds},
      {:lagrange_kernel, Lagrange.Tenancy.Tenant},
      {:lagrange_storage, Module.concat(["Lagrange.Assets.Asset"])},
      {:lagrange_kernel, :repo},
      {:lagrange_resource, :repo},
      {:lagrange_resource, :tenant_source},
      {:lagrange_resource, :effects_outbox},
      {:lagrange_resource, :operator_access},
      {:lagrange_resource, Lagrange.Verification.Runtime},
      {:lagrange_kernel, :identity_base_url},
      {:lagrange_kernel, :identity_from},
      {:lagrange_kernel, :token_signing_secret},
      {:lagrange_kernel, Lagrange.Mailer},
      {:lagrange_kernel, Lagrange.Metering.Changes.DeidentifyTenantRecords},
      {:lagrange_kernel, Lagrange.Tenancy.Lifecycle},
      {:lagrange_kernel, Lagrange.Platform},
      {:lagrange_kernel, :spend_bound_consulters},
      {:lagrange_engine, Module.concat(["Lagrange.Engine"]),
       only: ~w(pipelines pubsub task_supervisor store workspace tenants meter harness models)a},
      {:lagrange_engine, Module.concat(["Lagrange.Engine.Tenants.ActiveCache"])},
      {:lagrange_engine, Module.concat(["Lagrange.Engine.Roles.Model"])},
      {:lagrange_storage, Module.concat(["Lagrange.Storage.Filesystem"]),
       source: ~s|[root: Path.expand("../tmp/storage", __DIR__)]|}
    ]
    @sources ~w(mix.exs config/*.exs test/**/*.exs apps/*/mix.exs apps/*/config/*.exs
                apps/*/test/**/*.exs)
    @framework_root "Lagrange.Product.framework_root()"

    @doc false
    @spec migrate(Igniter.t()) :: Igniter.t()
    def migrate(igniter) do
      igniter =
        Enum.reduce(@sources, igniter, fn glob, igniter ->
          Enum.reduce(
            Path.wildcard(glob, match_dot: true),
            igniter,
            &Igniter.include_existing_file(&2, &1)
          )
        end)

      igniter =
        for path <- Lagrange.Product.Wiring.sources("."),
            File.read!(path) =~ "lagrange.exs",
            reduce: igniter,
            do: (igniter -> Igniter.include_existing_file(igniter, path))

      igniter =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            Path.extname(path) in [".ex", ".exs"],
            reduce: igniter do
          igniter -> rewrite(igniter, path)
        end

      igniter |> remove_checkout() |> prose()
    end

    defp prose(igniter) do
      case Lagrange.Product.Wiring.prose_findings(".") do
        [] ->
          igniter

        found ->
          Igniter.add_notice(
            igniter,
            "These lines still mention lagrange.exs; reword them by hand:\n" <>
              Enum.map_join(found, "\n", fn {path, line, _message} -> "#{path}:#{line}" end)
          )
      end
    end

    defp remove_checkout(igniter) do
      callers =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            {path, line, message} <-
              Lagrange.Product.Wiring.file_findings(path, Rewrite.Source.get(source, :content)),
            String.contains?(message, "lagrange.exs"),
            do: "#{path}:#{line} #{message}"

      cond do
        not File.exists?("lagrange.exs") ->
          igniter

        callers == [] ->
          Igniter.rm(igniter, "lagrange.exs")

        true ->
          Igniter.add_issue(
            igniter,
            "lagrange.exs stays until these stop naming it; call Lagrange.Product.framework_root/0 instead:\n" <>
              Enum.join(callers, "\n")
          )
      end
    end

    defp rewrite(igniter, path) do
      source = Rewrite.source!(igniter.rewrite, path)
      content = Rewrite.Source.get(source, :content)

      case transform(path, content) do
        {:ok, ^content, apart} ->
          append(igniter, apart)

        {:ok, updated, apart} ->
          igniter
          |> Igniter.update_file(path, &Rewrite.Source.update(&1, :content, updated))
          |> Igniter.format([path])
          |> append(apart)

        {:unfinished, message} ->
          Igniter.add_issue(igniter, message)
      end
    end

    defp append(igniter, apart) do
      Enum.reduce(apart, igniter, fn {path, text}, igniter ->
        igniter
        |> Igniter.include_existing_file(path)
        |> Igniter.update_file(path, fn source ->
          content = Rewrite.Source.get(source, :content)

          Rewrite.Source.update(
            source,
            :content,
            String.trim_trailing(content) <> "\n\n" <> text <> "\n"
          )
        end)
        |> Igniter.format([path])
      end)
    end

    @doc false
    @spec transform(Path.t(), String.t()) ::
            {:ok, String.t(), %{Path.t() => String.t()}} | {:unfinished, String.t()}
    def transform(path, content) do
      with {:ok, content, apart} <- inline_config(path, content) do
        updated =
          content
          |> references(path)
          |> drop_orphaned_attributes(content)
          |> fold_attribute(path)
          |> test_helper(path)
          |> drop_unused_bindings()

        {:ok, updated, apart}
      end
    end

    defp references(content, path) do
      with true <- String.contains?(content, "lagrange.exs"),
           {:ok, ast} <- Sourceror.parse_string(content) do
        {_ast, patches} =
          Macro.prewalk(ast, [], fn node, patches ->
            case reference(node, inline?(path)) do
              {:replace, text} -> {nil, [patch(node, text) | patches]}
              :keep -> {node, patches}
            end
          end)

        Sourceror.patch_string(content, patches)
      else
        _none -> content
      end
    end

    defp drop_orphaned_attributes(content, content), do: content

    defp drop_orphaned_attributes(content, original) do
      with {:ok, ast} <- Sourceror.parse_string(content),
           {:ok, was} <- Sourceror.parse_string(original) do
        orphans = MapSet.difference(attribute_reads(was), attribute_reads(ast))

        {_ast, ranges} =
          Macro.prewalk(ast, [], fn
            {:@, _, [{name, _, [_value]}]} = node, ranges when is_atom(name) ->
              if name in orphans,
                do: {node, [Sourceror.get_range(node) | ranges]},
                else: {node, ranges}

            node, ranges ->
              {node, ranges}
          end)

        lines = String.split(content, "\n")
        cut = MapSet.new(for %{start: s, end: e} <- ranges, line <- s[:line]..e[:line], do: line)

        lines
        |> Enum.with_index(1)
        |> Enum.reject(fn {_line, number} -> number in cut end)
        |> Enum.map_join("\n", &elem(&1, 0))
      else
        _unparsed -> content
      end
    end

    defp attribute_reads(ast) do
      {_ast, reads} =
        Macro.prewalk(ast, MapSet.new(), fn
          {:@, _, [{name, _, context}]} = node, reads when is_atom(name) and is_atom(context) ->
            {node, MapSet.put(reads, name)}

          node, reads ->
            {node, reads}
        end)

      reads
    end

    defp patch(node, text), do: %{range: Sourceror.get_range(node), change: text}

    defp reference(node, inline?) do
      case Lagrange.Product.Wiring.evaluation(node) do
        {:ok, file, base} when inline? ->
          case default(file, base) do
            {:ok, default} -> {:replace, inline(default)}
            :error -> :keep
          end

        {:ok, _file, _base} ->
          {:replace, @framework_root}

        :error ->
          unlisted(node)
      end
    end

    defp unlisted({:__block__, meta, [items]}) when is_list(items) do
      kept = Enum.reject(items, &checkout_name?/1)

      if length(kept) < length(items),
        do: {:replace, Sourceror.to_string({:__block__, meta, [kept]})},
        else: :keep
    end

    defp unlisted({:sigil_w, meta, [{:<<>>, string_meta, [words]}, modifiers]})
         when is_binary(words) do
      kept = words |> String.split() |> Enum.reject(&checkout_word?/1)

      if length(kept) < length(String.split(words)),
        do:
          {:replace,
           Sourceror.to_string(
             {:sigil_w, meta, [{:<<>>, string_meta, [Enum.join(kept, " ")]}, modifiers]}
           )},
        else: :keep
    end

    defp unlisted(_node), do: :keep

    defp checkout_name?({:__block__, _, [text]}) when is_binary(text), do: checkout_word?(text)
    defp checkout_name?(_item), do: false

    defp checkout_word?(word),
      do: word == "lagrange.exs" or String.ends_with?(word, "/lagrange.exs")

    defp default({:__block__, _, [file]}, base) when is_binary(file), do: located(file, base)

    defp default({:|>, _, [{:__block__, _, [file]}, {{:., _, [path, :expand]}, _, [base]}]}, nil)
         when is_binary(file),
         do: if(path?(path), do: located(file, base), else: :error)

    defp default({{:., _, [path, :expand]}, _, [{:__block__, _, [file]}, base]}, nil)
         when is_binary(file),
         do: if(path?(path), do: located(file, base), else: :error)

    defp default({{:., _, [path, :join]}, _, [base, {:__block__, _, [file]}]}, nil)
         when is_binary(file),
         do: if(path?(path), do: located(file, base), else: :error)

    defp default({:|>, _, [base, {{:., _, [path, :join]}, _, [{:__block__, _, [file]}]}]}, nil)
         when is_binary(file),
         do: if(path?(path), do: located(file, base), else: :error)

    defp default(_file, _base), do: :error

    defp path?({:__aliases__, _, [:Path]}), do: true
    defp path?(_module), do: false

    defp located(file, base) do
      with true <- checkout_word?(file) do
        deps = String.replace_suffix(file, "lagrange.exs", "") <> "deps/lagrange"

        {:ok,
         if(base == nil,
           do: inspect(deps),
           else: ~s|Path.expand(#{inspect(deps)}, #{Sourceror.to_string(base)})|
         )}
      else
        false -> :error
      end
    end

    defp inline?(path) do
      Path.basename(path) == "mix.exs" or "config" in Path.split(Path.dirname(path)) or
        (Path.dirname(path) == "." and String.starts_with?(Path.basename(path), ".")) or
        not kernel_project?(Path.dirname(path))
    end

    defp kernel_project?(dir) do
      mix = Path.join(dir, "mix.exs")

      cond do
        File.regular?(mix) ->
          mix |> File.read!() |> packages() |> Enum.any?(&(&1 in kernel_users()))

        dir in [".", "/"] ->
          false

        true ->
          kernel_project?(Path.dirname(dir))
      end
    end

    defp packages(mix),
      do: for([_all, name] <- Regex.scan(~r/\{:(lagrange_\w+)\b/, mix), do: name)

    defp kernel_users do
      graph =
        for mix <-
              Path.wildcard(
                Path.join(
                  Lagrange.Env.get("LAGRANGE_PATH") || "deps/lagrange",
                  "packages/*/mix.exs"
                )
              ),
            into: %{},
            do: {mix |> Path.dirname() |> Path.basename(), mix |> File.read!() |> packages()}

      reach(graph, MapSet.new(["lagrange_kernel"]))
    end

    defp reach(graph, users) do
      grown =
        for {name, deps} <- graph, Enum.any?(deps, &(&1 in users)), into: users, do: name

      if MapSet.equal?(grown, users), do: users, else: reach(graph, grown)
    end

    defp inline(default), do: ~s|(System.get_env("LAGRANGE_PATH") \|\| #{default})|

    defp fold_attribute(content, path) do
      with "mix.exs" <- Path.basename(path),
           [line, expression] <- Regex.run(~r/^\s*@lagrange (\(System[^\n]+\))\n/m, content),
           rest = String.replace(content, line, "", global: false),
           [_once] <- Regex.scan(~r/@lagrange\b/, rest) do
        inner = binary_part(expression, 1, byte_size(expression) - 2)
        String.replace(rest, "@lagrange", inner)
      else
        _other -> content
      end
    end

    defp test_helper(content, path) do
      if Path.basename(path) == "test_helper.exs",
        do: replace_statements(content, &migration_list/2),
        else: content
    end

    defp migration_list({:=, _meta, [{name, _, nil}, _value]}, text) when is_atom(name) do
      if Regex.match?(@migrations, text),
        do: {:replace, "#{name} = #{@own_migrations}"},
        else: :keep
    end

    defp migration_list(_node, _text), do: :keep

    defp drop_unused_bindings(content) do
      with true <- String.contains?(content, ["LAGRANGE_PATH", @framework_root]),
           {:ok, ast} <- Sourceror.parse_string(content) do
        drop_unused_bindings(content, statements(ast))
      else
        _other -> content
      end
    end

    defp drop_unused_bindings(content, statements) do
      unused =
        for {:=, _, [{name, _, nil}, value]} = node <- statements,
            is_atom(name),
            String.contains?(Sourceror.to_string(value), ["LAGRANGE_PATH", @framework_root]),
            not used?(name, List.delete(statements, node)),
            do: node

      if unused == [],
        do: content,
        else:
          replace_statements(content, fn node, _text ->
            if(node in unused, do: :remove, else: :keep)
          end)
    end

    defp inline_config(path, content) do
      with true <- config_file?(path),
           {:ok, ast} <- Sourceror.parse_string(content),
           wiring = wiring(statements(ast)),
           [first | _rest] <- wiring do
        own =
          replace_statements(content, fn node, _text ->
            if(node in wiring, do: :remove, else: :keep)
          end)

        case owned(path, content, own, wiring) do
          {:ok, per_env} ->
            {shared, apart} = place(per_env, path)

            content =
              replace_statements(content, fn node, _text ->
                cond do
                  node == first and shared != "" -> {:replace, shared}
                  node in wiring -> :remove
                  true -> :keep
                end
              end)

            {:ok, content, apart}

          {:error, message} ->
            {:unfinished, "#{path}:#{Sourceror.get_line(first)} #{message}"}
        end
      else
        false -> {:ok, content, %{}}
        [] -> {:ok, content, %{}}
        {:error, _parse} -> {:ok, content, %{}}
      end
    end

    defp config_file?(path),
      do: Path.extname(path) == ".exs" and Path.basename(Path.dirname(path)) == "config"

    defp wiring(statements) do
      vars = framework_vars(statements)

      imports =
        Enum.filter(statements, fn node ->
          contains?(node, :import_config) and
            (references?(node, vars) or
               String.contains?(Sourceror.to_string(node), "packages/lagrange_"))
        end)

      removed = unbind(statements, imports, vars)
      Enum.filter(statements, &(&1 in removed))
    end

    defp unbind(statements, removed, vars) do
      kept = statements -- removed

      more =
        for {:=, _, [{name, _, nil}, _value]} = node <- kept,
            name in vars,
            not used?(name, kept -- [node]),
            do: node

      if more == [], do: removed, else: unbind(statements, removed ++ more, vars)
    end

    defp framework_vars(statements) do
      Enum.reduce(statements, [], fn
        {:=, _, [{name, _, nil}, value]}, vars when is_atom(name) ->
          text = Sourceror.to_string(value)

          if String.contains?(text, ["lagrange.exs", "deps/lagrange", "LAGRANGE_PATH"]) or
               references?(value, vars),
             do: [name | vars],
             else: vars

        _node, vars ->
          vars
      end)
    end

    defp owned(path, content, own, wiring) do
      dir = Path.dirname(path)
      probe = Path.join(dir, ".lagrange_layout_#{System.unique_integer([:positive])}.exs")
      own_probe = Path.join(dir, ".lagrange_layout_own_#{System.unique_integer([:positive])}.exs")
      File.write!(probe, "import Config\n\n" <> Enum.map_join(wiring, "\n\n", &text(content, &1)))
      File.write!(own_probe, own)

      try do
        {:ok,
         for env <- @envs do
           packages = package_domains(env)
           rows = @product_owned ++ for({app, _domains} <- packages, do: {app, :ash_domains})
           domains = for {app, [_ | _] = list} <- packages, do: {app, [ash_domains: list]}
           imported = Config.Reader.read!(probe, env: env)

           framework =
             if path == "config/config.exs",
               do: Config.Reader.merge(domains, imported),
               else: imported

           product = Config.Reader.read!(own_probe, env: env)
           {env, Enum.flat_map(rows, &missing(&1, framework, product))}
         end}
      rescue
        error -> {:error, "could not read its framework config: " <> Exception.message(error)}
      after
        File.rm(probe)
        File.rm(own_probe)
      end
    end

    defp package_domains(env) do
      checkout = Lagrange.Env.get("LAGRANGE_PATH") || "deps/lagrange"

      graph =
        for mix <- Path.wildcard(Path.join(checkout, "packages/*/mix.exs")),
            into: %{},
            do: {mix |> Path.dirname() |> Path.basename(), mix |> File.read!() |> deps(env)}

      named =
        Enum.flat_map(["mix.exs" | Path.wildcard(Path.join(["apps", "*", "mix.exs"]))], fn mix ->
          if File.regular?(mix), do: deps(File.read!(mix), env), else: []
        end)

      for package <- Enum.sort(closure(named, graph, MapSet.new())),
          do:
            {String.to_atom(package),
             own_domains(Path.join([checkout, "packages", package]), package, env)}
    end

    defp deps(mix, env) do
      for [_dep, name, opts] <- Regex.scan(~r/\{:(lagrange_\w+)\b([^{}]*)\}/, mix),
          not (opts =~ ~r/\boptional:\s*true/),
          only <- [Regex.run(~r/\bonly:\s*(\[[^\]]*\]|:\w+)/, opts, capture: :all_but_first)],
          only == nil or ":#{env}" in List.flatten(Regex.scan(~r/:\w+/, hd(only))),
          do: name
    end

    defp closure([], _graph, seen), do: seen

    defp closure([package | rest], graph, seen) do
      cond do
        MapSet.member?(seen, package) ->
          closure(rest, graph, seen)

        Map.has_key?(graph, package) ->
          closure(graph[package] ++ rest, graph, MapSet.put(seen, package))

        true ->
          closure(rest, graph, seen)
      end
    end

    defp own_domains(dir, package, env) do
      config = Path.join(dir, "config/config.exs")

      if File.regular?(config) do
        get_in(Config.Reader.read!(config, env: env), [String.to_atom(package), :ash_domains])
      end
    rescue
      _unreadable -> nil
    end

    defp missing({app, key}, framework, product), do: missing({app, key, []}, framework, product)

    defp missing({app, key, opts}, framework, product) do
      given = get_in(framework, [app, key])
      set = get_in(product, [app, key])

      value =
        cond do
          given == nil ->
            nil

          set == nil ->
            given

          Keyword.keyword?(given) and Keyword.keyword?(set) ->
            Keyword.drop(given, Keyword.keys(set))

          true ->
            nil
        end

      value =
        if is_list(opts[:only]) and is_list(value),
          do: Keyword.take(value, opts[:only]),
          else: value

      cond do
        value in [nil, []] -> []
        source = opts[:source] -> [{app, key, {:source, source}}]
        true -> [{app, key, value}]
      end
    end

    defp place(per_env, path) do
      everywhere =
        per_env |> Enum.map(&MapSet.new(elem(&1, 1))) |> Enum.reduce(&MapSet.intersection/2)

      shared = for entry <- elem(hd(per_env), 1), entry in everywhere, do: entry
      dir = Path.dirname(path)

      {guarded, apart} =
        Enum.reduce(per_env, {[], %{}}, fn {env, entries}, {guarded, apart} ->
          case entries -- shared do
            [] ->
              {guarded, apart}

            entries ->
              env_file = Path.join(dir, "#{env}.exs")

              if File.exists?(env_file),
                do: {guarded, Map.put(apart, env_file, render(entries))},
                else:
                  {guarded ++
                     ["if config_env() == #{inspect(env)} do\n#{render(entries)}\nend"], apart}
          end
        end)

      {Enum.join(Enum.reject([render(shared) | guarded], &(&1 == "")), "\n\n"), apart}
    end

    defp render(entries) do
      Enum.map_join(entries, "\n", fn {app, key, value} ->
        value =
          case value do
            {:source, source} -> Code.string_to_quoted!(source)
            value -> Macro.escape(value)
          end

        args =
          if Macro.classify_atom(key) == :alias,
            do: [app, key, value],
            else: [app, [{key, value}]]

        Sourceror.to_string({:config, [], args}, locals_without_parens: [config: :*])
      end)
    end

    defp replace_statements(content, decide) do
      {:ok, ast} = Sourceror.parse_string(content)
      lines = String.split(content, "\n")

      edits =
        for node <- statements(ast),
            decision = decide.(node, text(content, node)),
            decision != :keep do
          {first, last} = lines(node)
          {first, last, decision}
        end

      edits
      |> Enum.sort_by(&elem(&1, 0), :desc)
      |> Enum.reduce(lines, fn {first, last, decision}, lines ->
        {before, rest} = Enum.split(lines, first - 1)
        {_cut, after_} = Enum.split(rest, last - first + 1)

        case decision do
          :remove -> before ++ drop_blank(before, after_)
          {:replace, text} -> before ++ String.split(text, "\n") ++ after_
        end
      end)
      |> Enum.join("\n")
    end

    defp drop_blank(before, ["" | rest]) when before == [], do: rest

    defp drop_blank(before, ["" | rest] = after_),
      do: if(List.last(before) == "", do: rest, else: after_)

    defp drop_blank(_before, after_), do: after_

    defp text(content, node) do
      {first, last} = lines(node)

      content
      |> String.split("\n")
      |> Enum.slice((first - 1)..(last - 1)//1)
      |> Enum.join("\n")
    end

    defp lines(node) do
      range = Sourceror.get_range(node, include_comments: true)

      {_node, first} =
        Macro.prewalk(node, range.start[:line], fn
          {_form, meta, _args} = node, first when is_list(meta) ->
            comments = Keyword.get(meta, :leading_comments) || []
            {node, Enum.reduce(comments, first, &min(&1.line, &2))}

          node, first ->
            {node, first}
        end)

      {first, range.end[:line]}
    end

    defp statements({:__block__, _, statements}) when is_list(statements), do: statements
    defp statements(node), do: [node]

    defp contains?(ast, form) do
      {_ast, found} =
        Macro.prewalk(ast, false, fn
          {^form, _, _} = node, _found -> {node, true}
          node, found -> {node, found}
        end)

      found
    end

    defp references?(ast, vars) do
      {_ast, found} =
        Macro.prewalk(ast, false, fn
          {name, _, nil} = node, found when is_atom(name) -> {node, found or name in vars}
          node, found -> {node, found}
        end)

      found
    end

    defp used?(name, statements), do: Enum.any?(statements, &references?(&1, [name]))
  end
end
