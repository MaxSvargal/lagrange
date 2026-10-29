if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade.Layout do
    @moduledoc """
    Moves a product off `lagrange.exs` (`platform/FR-079`). Each evaluation
    of it becomes the inline expression, and `@lagrange` folds into
    `lagrange/1`. The package config files a config file imports are
    inlined per environment, a test helper's package migration list becomes
    `LagrangeTestKit.migration_paths/0`, `.gatehouse.exs` stops listing
    `lagrange.exs`, and the file goes.
    """

    @evaluation ~r/"((?:\.\.\/)*)lagrange\.exs"\s*(\|>\s*Path\.expand\(__DIR__\)\s*)?\|>\s*Code\.eval_file\(\)\s*\|>\s*elem\(0\)/
    @call ~r/Code\.eval_file\(\s*"((?:\.\.\/)*)lagrange\.exs"\s*\)\s*\|>\s*elem\(0\)/
    @migrations ~r/lagrange_\w+\/(?:priv\/repo|dev\/standalone)|packages\[:lagrange_\w+\]|dev\/standalone\/migrations/
    @own_migrations ~s|LagrangeTestKit.migration_paths() ++ [Path.expand("../priv/repo/migrations", __DIR__)]|
    @envs [:dev, :test, :prod]
    @sources ~w(mix.exs .gatehouse.exs config/*.exs test/**/*.exs apps/*/mix.exs apps/*/config/*.exs
                apps/*/test/**/*.exs)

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

      app = Mix.Project.config()[:app]

      igniter =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            String.ends_with?(path, ".exs") or Path.basename(path) == "mix.exs",
            reduce: igniter do
          igniter -> rewrite(igniter, path, app)
        end

      if File.exists?("lagrange.exs"), do: Igniter.rm(igniter, "lagrange.exs"), else: igniter
    end

    defp rewrite(igniter, path, app) do
      source = Rewrite.source!(igniter.rewrite, path)
      content = Rewrite.Source.get(source, :content)

      case transform(path, content, app) do
        {:ok, ^content} ->
          igniter

        {:ok, updated} ->
          igniter
          |> Igniter.update_file(path, &Rewrite.Source.update(&1, :content, updated))
          |> Igniter.format([path])

        {:warning, message} ->
          Igniter.add_warning(igniter, "#{path}: #{message}")
      end
    end

    @doc false
    @spec transform(Path.t(), String.t(), atom()) :: {:ok, String.t()} | {:warning, String.t()}
    def transform(path, content, app) do
      with {:ok, content} <- inline_config(path, content, app) do
        content =
          content
          |> expressions()
          |> fold_attribute(path)
          |> test_helper(path)
          |> gatehouse(path)
          |> drop_unused_bindings()

        {:ok, content}
      end
    end

    defp expressions(content) do
      content
      |> then(
        &Regex.replace(@evaluation, &1, fn _all, rel, expand ->
          if expand == "",
            do: inspect(rel <> "deps/lagrange") |> inline(),
            else: inline(~s|Path.expand("#{rel}deps/lagrange", __DIR__)|)
        end)
      )
      |> then(
        &Regex.replace(@call, &1, fn _all, rel -> inline(inspect(rel <> "deps/lagrange")) end)
      )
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

    defp gatehouse(content, path) do
      if Path.basename(path) == ".gatehouse.exs",
        do:
          content
          |> String.replace(~r/"lagrange\.exs",\s*/, "")
          |> String.replace(~r/,\s*"lagrange\.exs"/, ""),
        else: content
    end

    defp drop_unused_bindings(content) do
      with true <- String.contains?(content, "LAGRANGE_PATH"),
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
            String.contains?(Sourceror.to_string(value), "LAGRANGE_PATH"),
            not used?(name, List.delete(statements, node)),
            do: node

      if unused == [],
        do: content,
        else:
          replace_statements(content, fn node, _text ->
            if(node in unused, do: :remove, else: :keep)
          end)
    end

    defp inline_config(path, content, app) do
      with true <- config_file?(path),
           {:ok, ast} <- Sourceror.parse_string(content),
           statements = statements(ast),
           wiring = wiring(statements),
           true <- wiring != [] do
        case inlined(path, content, wiring, app) do
          {:ok, text} ->
            [first | _rest] = wiring

            {:ok,
             replace_statements(content, fn node, _text ->
               cond do
                 node == first -> {:replace, text}
                 node in wiring -> :remove
                 true -> :keep
               end
             end)}

          {:error, message} ->
            {:warning, message}
        end
      else
        false -> {:ok, content}
        {:error, _parse} -> {:ok, content}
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

    defp inlined(path, content, wiring, app) do
      probe =
        Path.join(
          Path.dirname(path),
          ".lagrange_layout_#{System.unique_integer([:positive])}.exs"
        )

      File.write!(probe, "import Config\n\n" <> Enum.map_join(wiring, "\n\n", &text(content, &1)))

      try do
        texts =
          for env <- @envs do
            {_config, imports} = Config.Reader.read_imports!(probe, env: env)
            imports = imports |> Enum.reverse() |> List.delete(Path.expand(probe))
            {env, expand_direct(imports, env, app)}
          end

        {:ok, branches(texts)}
      rescue
        error -> {:error, "could not inline its framework config: " <> Exception.message(error)}
      after
        File.rm(probe)
      end
    end

    defp expand_direct(imports, env, app) do
      {chunks, _covered} =
        Enum.reduce(imports, {[], MapSet.new()}, fn file, {chunks, covered} ->
          if MapSet.member?(covered, file) do
            {chunks, covered}
          else
            {text, files} = expand(file, env, app)
            {[text | chunks], MapSet.union(covered, MapSet.new([file | files]))}
          end
        end)

      chunks |> Enum.reverse() |> Enum.reject(&(&1 == "")) |> Enum.join("\n\n")
    end

    defp expand(file, env, app) do
      source = File.read!(file)
      expand_statements(statements(Sourceror.parse_string!(source)), source, file, env, app)
    end

    defp expand_statements(statements, source, file, env, app) do
      {chunks, files} =
        Enum.reduce(statements, {[], []}, fn node, {chunks, files} ->
          {chunk, more} = expand_statement(node, source, file, env, app)
          {[chunk | chunks], files ++ more}
        end)

      {chunks |> Enum.reverse() |> join(), files}
    end

    defp expand_statement(
           {:import, _, [{:__aliases__, _, [:Config]}]},
           _source,
           _file,
           _env,
           _app
         ),
         do: {:drop, []}

    defp expand_statement({:import_config, _, [arg]} = node, source, file, env, app) do
      case literal(arg) do
        {:ok, relative} ->
          nested = Path.expand(relative, Path.dirname(file))
          {text, files} = expand(nested, env, app)
          {{:text, text}, [nested | files]}

        :error ->
          {{:lines, text(source, node)}, []}
      end
    end

    defp expand_statement({:if, _, [condition, [{_do, body}]]} = node, source, file, env, app) do
      if contains?(node, :import_config) do
        if holds?(condition, env, app) do
          expand_statements(statements(body), source, file, env, app)
          |> then(fn {text, files} -> {{:text, text}, files} end)
        else
          {:drop, []}
        end
      else
        {{:lines, text(source, node)}, []}
      end
    end

    defp expand_statement(node, source, _file, _env, _app), do: {{:lines, text(source, node)}, []}

    defp join(chunks) do
      chunks
      |> Enum.chunk_by(&match?({:lines, _}, &1))
      |> Enum.flat_map(fn
        [{:lines, _} | _] = run -> [Enum.map_join(run, "\n", fn {:lines, text} -> text end)]
        run -> for {:text, text} <- run, do: text
      end)
      |> Enum.reject(&(&1 in ["", :drop]))
      |> Enum.join("\n\n")
    end

    defp holds?(condition, env, app) do
      quoted =
        condition
        |> Sourceror.to_string()
        |> Code.string_to_quoted!()
        |> Macro.prewalk(fn
          {:config_env, _, []} -> env
          {{:., _, [{:__aliases__, _, [:Mix, :Project]}, :config]}, _, []} -> [app: app]
          node -> node
        end)

      {value, _binding} = Code.eval_quoted(quoted)
      value
    end

    defp literal({:__block__, _, [string]}) when is_binary(string), do: {:ok, string}
    defp literal(string) when is_binary(string), do: {:ok, string}
    defp literal(_node), do: :error

    defp branches(texts) do
      groups = texts |> Enum.group_by(&elem(&1, 1), &elem(&1, 0)) |> Enum.to_list()

      case groups do
        [{text, _envs}] ->
          text

        groups ->
          [{default, _} | rest] = Enum.sort_by(groups, fn {_text, envs} -> -length(envs) end)

          clauses =
            for {text, envs} <- Enum.sort_by(rest, &elem(&1, 1)) do
              head =
                case envs do
                  [env] -> inspect(env)
                  envs -> "env when env in #{inspect(envs)}"
                end

              "#{head} ->\n#{text}\n"
            end

          "case config_env() do\n" <>
            Enum.join(clauses, "\n") <> "\n_ ->\n" <> default <> "\nend"
      end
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
