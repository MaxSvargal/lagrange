if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade.TestHelper do
    # Moves a product's test helpers to `LagrangeTestKit.start_platform/1` under a `test` alias
    # passing `--no-start` (`testing/FR-920`). Only the start call and what a proof shows it alone
    # needed change. An option no proof covers stays on the new call, every other statement stays
    # where it was, and a helper no proof can read fails the upgrade with its line
    # (`platform/FR-090`).
    @moduledoc false

    alias Lagrange.Product.Upgrade.ConfigPrune
    alias Lagrange.Product.Wiring
    alias Sourceror.Zipper

    @test_repo Module.concat(["Lagrange.Platform.TestRepo"])
    @kit Module.concat(["LagrangeTestKit"])
    @kit_database Module.concat(["LagrangeTestKit.Database"])
    @template Module.concat(["Lagrange.Platform.Release.Template"])
    @project_migrations ~r{^(?:\.\./\.\./[a-z0-9_]+/|\.\./)priv/repo/migrations$}
    @hand_tree [
      Module.concat(["AshOban"]),
      Module.concat(["Oban"]),
      Module.concat(["Oban.Plugins.Cron"]),
      Module.concat(["Phoenix.PubSub"]),
      Module.concat(["Supervisor"]),
      Lagrange.Platform.Supervisor,
      Lagrange.Platform.PubSub,
      @test_repo,
      Lagrange.Tenancy.FairEngine,
      Module.concat(["Lagrange.Engine"]),
      Module.concat(["Lagrange.Engine.Config"]),
      Module.concat(["Lagrange.Engine.Supervisor"]),
      Module.concat(["Lagrange.Engine.TestSupervisor"]),
      Module.concat(["Lagrange.Storage.Extension"])
    ]
    @hand_tree_atoms ~w(ok manual one_for_one repo engine testing queues plugins strategy name)a

    @typep class ::
             :plain
             | :on_platform
             | {:start, Macro.t()}
             | {:requires, Path.t()}
             | {:unreadable, pos_integer()}

    @doc """
    Rewrites each helper and answers whether any suite reaches the platform through the kit.
    """
    @spec migrate(Igniter.t(), module(), module() | nil) :: {Igniter.t(), boolean()}
    def migrate(igniter, product, repo) do
      helpers =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            path =~ ~r{^(?:apps/[^/]+/)?test/test_helper\.exs$},
            do: {path, classify(Rewrite.Source.get(source, :content), path)}

      igniter =
        Enum.reduce(helpers, igniter, fn {path, class}, igniter ->
          rewrite(igniter, path, class, product, repo)
        end)

      on_kit = for {path, class} <- helpers, on_kit?(class), do: path
      requiring = for {path, {:requires, target}} <- helpers, target in on_kit, do: path

      igniter =
        Enum.reduce(on_kit ++ requiring, igniter, fn helper, igniter ->
          test_alias(igniter, helper)
        end)

      {igniter, on_kit != []}
    end

    defp on_kit?(:on_platform), do: true
    defp on_kit?({:start, _call}), do: true
    defp on_kit?(_class), do: false

    @spec classify(String.t(), Path.t()) :: class()
    defp classify(content, path) do
      quoted = Sourceror.parse_string!(content)
      statements = statements(quoted)
      aliases = aliases(statements)

      starts = kit_calls(quoted, aliases, :start)
      on_platform = kit_calls(quoted, aliases, :start_platform)

      cond do
        imports_kit?(quoted, aliases) ->
          {:unreadable, 1}

        starts == [] and on_platform != [] ->
          :on_platform

        starts == [] ->
          required(statements, path) || :plain

        match?([_], starts) and on_platform == [] and hd(starts) in statements ->
          {:start, hd(starts)}

        true ->
          {:unreadable, Sourceror.get_line(hd(starts))}
      end
    end

    defp statements({:__block__, _, statements} = node) do
      if match?([_], statements) and not is_tuple(hd(statements)), do: [node], else: statements
    end

    defp statements(single), do: [single]

    defp kit_calls(quoted, aliases, name) do
      for {{:., _, [{:__aliases__, _, _} = module, ^name]}, _, _} = call <-
            Macro.prewalker(quoted),
          expand(module, aliases) == @kit,
          do: call
    end

    defp imports_kit?(quoted, aliases) do
      Enum.any?(Macro.prewalker(quoted), fn
        {:import, _, [{:__aliases__, _, _} = module | _]} -> expand(module, aliases) == @kit
        _node -> false
      end)
    end

    defp required(statements, path) do
      Enum.find_value(statements, fn
        {{:., _, [{:__aliases__, _, [:Code]}, name]}, _, [target | _]}
        when name in [:require_file, :load_file] ->
          case ConfigPrune.literal(target) do
            {:ok, relative} when is_binary(relative) ->
              {:requires, relative |> Path.expand(Path.dirname(path)) |> Path.relative_to_cwd()}

            _not_literal ->
              nil
          end

        _statement ->
          nil
      end)
    end

    defp rewrite(igniter, path, {:unreadable, line}, product, _repo) do
      Igniter.add_issue(
        igniter,
        "#{path}:#{line} starts the kit in a way the upgrade cannot read. Make it one statement, " <>
          "`LagrangeTestKit.start_platform(product: #{inspect(product)})`, by hand."
      )
    end

    defp rewrite(igniter, path, {:start, call}, product, repo) do
      content = igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)
      context = context(content, repo)

      case plan(call, context) do
        {:ok, kept, proven} ->
          text = rewritten(content, call, kept, proven, context, product)

          igniter
          |> Igniter.update_file(path, &Rewrite.Source.update(&1, :content, text))
          |> Igniter.format([path])

        {:own_work, line, what} ->
          Igniter.add_issue(
            igniter,
            "#{path}:#{line} #{what}. Move it to " <>
              "`LagrangeTestKit.start_platform(product: #{inspect(product)}, after: fun)` by hand."
          )
      end
    end

    defp rewrite(igniter, _path, _class, _product, _repo), do: igniter

    # The statements and aliases proofs read, by the name a helper knows them.
    defp context(content, repo) do
      statements = content |> Sourceror.parse_string!() |> statements()

      %{
        statements: statements,
        aliases: aliases(statements),
        bindings: bindings(statements),
        repo: repo
      }
    end

    defp bindings(statements) do
      counted =
        for {:=, _, [left, _right]} = statement <- statements,
            name <- bound(left),
            do: {name, statement}

      for {name, [statement]} <- Enum.group_by(counted, &elem(&1, 0), &elem(&1, 1)),
          into: %{},
          do: {name, statement}
    end

    defp bound(left) do
      for {name, _, context} <- Macro.prewalker(left), is_atom(name), is_atom(context), do: name
    end

    defp plan({_dot, meta, args}, context) do
      unreadable = {:own_work, meta[:line], "starts the kit with options it cannot read"}

      case args do
        [] ->
          {:ok, [], []}

        [{:__block__, _, [[]]}] ->
          {:ok, [], []}

        [options] ->
          case ConfigPrune.pairs(options) do
            [] -> unreadable
            pairs -> prove(pairs, context)
          end

        _more ->
          unreadable
      end
    end

    defp prove(pairs, context) do
      Enum.reduce_while(pairs, {:ok, [], []}, fn {key, node} = pair, {:ok, kept, proven} ->
        {:ok, name} = ConfigPrune.literal(key)

        case proof(name, node, context) do
          {:proven, statements} -> {:cont, {:ok, kept, proven ++ statements}}
          :kept -> {:cont, {:ok, kept ++ [pair], proven}}
          {:own_work, _line, _what} = own -> {:halt, own}
        end
      end)
    end

    defp proof(:migrations, node, context) do
      case migrations(node, context) do
        {:ok, statements} -> {:proven, statements}
        :error -> :kept
      end
    end

    defp proof(:template, {{:., _, [{:__aliases__, _, _} = module, :files]}, _, []}, context) do
      if expand(module, context.aliases) == @template, do: {:proven, []}, else: :kept
    end

    defp proof(:build, node, context) do
      case build(node, context) do
        {:ok, statements} ->
          {:proven, statements}

        :error ->
          {:own_work, Sourceror.get_line(node),
           "builds its template database by hand, and `start_platform` builds its own"}
      end
    end

    defp proof(:after, node, context) do
      if hand_tree?(node, context.aliases),
        do: {:proven, []},
        else:
          {:own_work, Sourceror.get_line(node), "starts more than the platform in its `after:`"}
    end

    defp proof(:repos, {:__block__, _, [nodes]}, %{repo: repo} = context)
         when not is_nil(repo) and is_list(nodes) do
      named =
        Enum.map(nodes, fn
          {:__aliases__, _, _} = module -> expand(module, context.aliases)
          _not_a_module -> nil
        end)

      if Enum.all?(named, &(&1 in [repo, @test_repo])), do: {:proven, []}, else: :kept
    end

    defp proof(:sandbox, node, _context) do
      if ConfigPrune.literal(node) == {:ok, :manual}, do: {:proven, []}, else: :kept
    end

    defp proof(_other, _node, _context), do: :kept

    defp migrations(node, context) do
      {resolved, statements} = chase(node, context)

      if kit_migrations?(resolved, context), do: {:ok, statements}, else: :error
    end

    defp kit_migrations?(
           {{:., _, [{:__aliases__, _, _} = module, :migration_paths]}, _, []},
           context
         ),
         do: expand(module, context.aliases) == @kit

    defp kit_migrations?({:++, _, [left, right]}, context) do
      kit_migrations?(left, context) and project_paths?(right)
    end

    defp kit_migrations?(_node, _context), do: false

    defp project_paths?({:__block__, _, [list]}) when is_list(list),
      do: Enum.all?(list, &project_path?/1)

    defp project_paths?(_node), do: false

    defp project_path?(
           {{:., _, [{:__aliases__, _, [:Path]}, :expand]}, _, [path, {:__DIR__, _, _}]}
         ) do
      case ConfigPrune.literal(path) do
        {:ok, relative} when is_binary(relative) -> relative =~ @project_migrations
        _not_literal -> false
      end
    end

    defp project_path?(_node), do: false

    defp chase({name, _, context} = var, %{bindings: bindings}) when is_atom(context) do
      case bindings do
        %{^name => {:=, _, [{^name, _, _}, value]} = statement} -> {value, [statement]}
        _unbound -> {var, []}
      end
    end

    defp chase(node, _context), do: {node, []}

    defp build({{:., _, [{:__aliases__, _, _} = module, :mix_build]}, _, args}, context) do
      with @kit_database <- expand(module, context.aliases),
           {:ok, statement, source} <- one_binding(args, context),
           {{:., _, [{:__aliases__, _, _} = template, :build]}, _, [paths, deps]} <- source,
           @template <- expand(template, context.aliases),
           true <- deps_path?(deps),
           {:ok, statements} <- migrations(paths, context) do
        {:ok, [statement | statements]}
      else
        _not_the_kit -> :error
      end
    end

    defp build(_node, _context), do: :error

    defp one_binding(args, context) do
      names = for {name, _, var_context} <- args, is_atom(var_context), do: name

      with true <- length(names) == length(args) and names != [],
           [{:=, _, [_left, source]} = statement] <-
             names |> Enum.map(&Map.get(context.bindings, &1)) |> Enum.uniq() do
        {:ok, statement, source}
      else
        _other -> :error
      end
    end

    defp deps_path?({{:., _, [{:__aliases__, _, [:Mix, :Project]}, :deps_path]}, _, []}), do: true
    defp deps_path?(_node), do: false

    defp hand_tree?({:fn, _, [{:->, _, [[], body]}]}, aliases) do
      bound =
        for {:=, _, [left, _right]} <- Macro.prewalker(body), name <- bound(left), do: name

      hand_tree_node?(body, aliases, bound)
    end

    defp hand_tree?(_node, _aliases), do: false

    defp hand_tree_node?({:__block__, _, items}, aliases, bound),
      do: Enum.all?(items, &hand_tree_node?(&1, aliases, bound))

    defp hand_tree_node?({:=, _, [left, right]}, aliases, bound),
      do: hand_tree_node?(left, aliases, bound) and hand_tree_node?(right, aliases, bound)

    defp hand_tree_node?({:__aliases__, _, _} = module, aliases, _bound),
      do: expand(module, aliases) in @hand_tree

    defp hand_tree_node?(
           {{:., _, [{:__aliases__, _, _} = module, _fun]}, _, args},
           aliases,
           bound
         ),
         do:
           expand(module, aliases) in @hand_tree and
             Enum.all?(args, &hand_tree_node?(&1, aliases, bound))

    defp hand_tree_node?({:{}, _, items}, aliases, bound),
      do: Enum.all?(items, &hand_tree_node?(&1, aliases, bound))

    defp hand_tree_node?({name, _, context}, _aliases, bound)
         when is_atom(name) and is_atom(context),
         do: name in bound

    defp hand_tree_node?({left, right}, aliases, bound),
      do: hand_tree_node?(left, aliases, bound) and hand_tree_node?(right, aliases, bound)

    defp hand_tree_node?(list, aliases, bound) when is_list(list),
      do: Enum.all?(list, &hand_tree_node?(&1, aliases, bound))

    defp hand_tree_node?(atom, _aliases, _bound) when is_atom(atom), do: atom in @hand_tree_atoms
    defp hand_tree_node?(_other, _aliases, _bound), do: false

    defp rewritten(content, {_dot, _meta, args} = call, kept, proven, context, product) do
      all_options = args |> List.first([]) |> ConfigPrune.pairs()
      dropped = Enum.reject(all_options, &(&1 in kept))
      others = List.delete(context.statements, call)

      gone = gone_bindings(Enum.uniq(proven), others, kept)
      kept_nodes = {others -- gone, kept}
      gone_aliases = gone_aliases(others -- gone, kept_nodes, {gone, dropped})

      options =
        for {key, node} <- kept do
          {:ok, name} = ConfigPrune.literal(key)
          "#{name}: #{Sourceror.to_string(node)}"
        end

      text =
        "LagrangeTestKit.start_platform(" <>
          Enum.join(["product: #{inspect(product)}" | options], ", ") <> ")"

      Sourceror.patch_string(content, [
        %{range: Sourceror.get_range(call), change: text}
        | Enum.map(gone ++ gone_aliases, &line_removal/1)
      ])
    end

    # A proven binding goes once nothing that stays reads what it binds.
    defp gone_bindings(proven, others, kept) do
      still_read =
        for statement <- proven,
            name <- bound(elem(statement, 2) |> hd()),
            reads?(name, {others -- proven, kept}),
            do: statement

      case proven -- still_read do
        ^proven -> proven
        fewer -> gone_bindings(fewer, others, kept)
      end
    end

    defp reads?(name, nodes) do
      Enum.any?(Macro.prewalker(nodes), fn
        {^name, _, context} when is_atom(context) -> true
        _node -> false
      end)
    end

    # An alias goes when only what went named it.
    defp gone_aliases(statements, {stay, kept}, went) do
      for {:alias, _, [{:__aliases__, _, parts}]} = statement <- statements,
          short = List.last(parts),
          names?(short, went),
          not names?(short, {List.delete(stay, statement), kept}),
          do: statement
    end

    defp names?(short, nodes) do
      Enum.any?(Macro.prewalker(nodes), fn
        {:__aliases__, _, [^short | _]} -> true
        _node -> false
      end)
    end

    defp line_removal(statement) do
      %{start: start, end: finish} = Sourceror.get_range(statement)

      %{
        range: %{
          start: [line: start[:line], column: 1],
          end: [line: finish[:line] + 1, column: 1]
        },
        change: ""
      }
    end

    defp aliases(statements) do
      Enum.reduce(statements, %{}, fn
        {:alias, _, [{:__aliases__, _, parts}]}, acc ->
          Map.put(acc, List.last(parts), parts)

        {:alias, _, [{:__aliases__, _, parts}, [{_as, {:__aliases__, _, [short]}}]]}, acc ->
          Map.put(acc, short, parts)

        {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, items}]}, acc ->
          Enum.reduce(items, acc, fn {:__aliases__, _, parts}, acc ->
            Map.put(acc, List.last(parts), base ++ parts)
          end)

        _statement, acc ->
          acc
      end)
    end

    defp expand({:__aliases__, _, [head | rest] = parts}, aliases) do
      if Enum.all?(parts, &is_atom/1),
        do: Module.concat(Map.get(aliases, head, [head]) ++ rest),
        else: nil
    end

    defp test_alias(igniter, helper) do
      mix_path =
        helper
        |> Path.dirname()
        |> Path.dirname()
        |> Path.join("mix.exs")
        |> Path.relative_to(".")

      igniter = Igniter.include_existing_file(igniter, mix_path, required?: false)

      if Igniter.exists?(igniter, mix_path) do
        source = Rewrite.source!(igniter.rewrite, mix_path)

        if Wiring.no_start?(Rewrite.Source.get(source, :content)),
          do: igniter,
          else: write_alias(igniter, mix_path, source)
      else
        Igniter.add_issue(
          igniter,
          "#{helper}:1 has no mix.exs beside its test directory to hold `test: \"test --no-start\"`."
        )
      end
    end

    defp write_alias(igniter, mix_path, source) do
      zipper = source |> Rewrite.Source.get(:quoted) |> Zipper.zip()

      case written_alias(zipper) do
        {:ok, _written} ->
          Igniter.update_elixir_file(igniter, mix_path, &written_alias/1)

        :error ->
          Igniter.add_issue(
            igniter,
            "#{mix_path}:#{project_line(zipper)} holds its aliases in a way the upgrade cannot " <>
              "write. Its `test` alias must run `test --no-start`: add it by hand."
          )
      end
    end

    defp written_alias(zipper) do
      case aliases_list(zipper) do
        {:ok, list} -> put_test(list)
        :error -> add_aliases(zipper)
      end
    end

    defp project_line(zipper) do
      case Igniter.Code.Function.move_to_def(zipper, :project, 0) do
        {:ok, body} -> Sourceror.get_line(Zipper.node(body), 1)
        :error -> 1
      end
    end

    defp aliases_list(zipper) do
      with :error <- defined_aliases(zipper), do: project_aliases(zipper)
    end

    defp defined_aliases(zipper) do
      with {:ok, body} <- Igniter.Code.Function.move_to_defp(zipper, :aliases, 0),
           body = Igniter.Code.Common.rightmost(body),
           true <- Igniter.Code.List.list?(body) do
        {:ok, body}
      else
        _none -> :error
      end
    end

    defp project_aliases(zipper) do
      with {:ok, list} <- project_list(zipper),
           {:ok, value} <- Igniter.Code.Keyword.get_key(list, :aliases),
           true <- Igniter.Code.List.list?(value) do
        {:ok, value}
      else
        _none -> :error
      end
    end

    defp project_list(zipper) do
      with {:ok, body} <- Igniter.Code.Function.move_to_def(zipper, :project, 0),
           body = Igniter.Code.Common.rightmost(body),
           true <- Igniter.Code.List.list?(body) do
        {:ok, body}
      else
        _none -> :error
      end
    end

    defp add_aliases(zipper) do
      with {:ok, list} <- project_list(zipper) do
        Igniter.Code.Keyword.set_keyword_key(
          list,
          :aliases,
          Sourceror.parse_string!(~s|[test: "test --no-start"]|),
          fn _not_a_list -> :error end
        )
      end
    end

    defp put_test(list) do
      Igniter.Code.Keyword.set_keyword_key(list, :test, "test --no-start", &starting_none/1)
    end

    defp starting_none(zipper) do
      case Zipper.node(zipper) do
        {:__block__, meta, ["test" <> _ = command]} ->
          {:ok, Zipper.replace(zipper, {:__block__, meta, [no_start(command)]})}

        {:__block__, meta, [commands]} when is_list(commands) ->
          if Enum.any?(commands, &match?({:__block__, _, ["test" <> _]}, &1)),
            do:
              {:ok,
               Zipper.replace(zipper, {:__block__, meta, [Enum.map(commands, &no_start_node/1)]})},
            else: :error

        _not_a_test_command ->
          :error
      end
    end

    defp no_start_node({:__block__, meta, ["test" <> _ = command]}),
      do: {:__block__, meta, [no_start(command)]}

    defp no_start_node(node), do: node

    defp no_start(command) do
      if command =~ "--no-start", do: command, else: command <> " --no-start"
    end
  end
end
