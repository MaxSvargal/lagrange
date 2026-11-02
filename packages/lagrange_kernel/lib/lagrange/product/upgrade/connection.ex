if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade.Connection do
    @moduledoc """
    Moves a product to the one connection. Its wiring facts move from config to its
    definition (`platform/FR-102`), each key equal to a package's default goes
    (`platform/FR-079`), its `Application` starts `Lagrange.Platform` (`platform/FR-086`), its
    test helper calls `LagrangeTestKit.start_platform/1` under a `test` alias passing
    `--no-start` (`testing/FR-920`), and its `runtime.exs` reads the name table
    (`platform/FR-087`). What it cannot rewrite it names in a notice, with the replacement.
    """

    alias Lagrange.Product.Names
    alias Lagrange.Product.Upgrade
    alias Sourceror.Zipper

    @typedoc "Where a config value sits: an application key, or one option under it."
    @type place :: {atom(), term()} | {atom(), term(), atom()}

    @typedoc """
    What a package answers when a product sets nothing. `suite` holds what only a suite gets, so
    a value equal to it goes from `config/test.exs` alone.
    """
    @type defaults :: %{shipped: %{place() => term()}, suite: %{place() => term()}}

    @engine Module.concat(["Lagrange.Engine"])
    @facts %{
      {:lagrange_engine, @engine, :pipelines} => [:engine, :pipelines],
      {:lagrange_engine, @engine, :event_sinks} => [:engine, :event_sinks],
      {:lagrange_kernel, Lagrange.Tenancy.Lifecycle, :participants} => [:tenancy, :participants],
      {:lagrange_kernel, Lagrange.Platform, :product_name} => [:identity, :name]
    }
    @former_keys [{:lagrange_resource, :repo}]
    @suite_connects ~w(username password hostname port database pool pool_size)a
    @test_repo Module.concat(["Lagrange.Platform.TestRepo"])
    @platform_application [:Lagrange, :Platform, :Application]
    @platform_app_name "Lagrange.Platform.Application"
    @former_call ~r/Lagrange\.Platform\.Application\.(?:boot!|children|oban_config)\(|\bApplication\.(?:boot!|children|oban_config)\(|\bboot!\(|start_platform\?/
    @application_alias ~r/^\s*alias Lagrange\.Platform\.Application\n/m
    @start_for_real ~r/Application\.put_env\(:(\w+), :start_platform\?, true\)/
    @hand_tree [
      Module.concat(["AshOban"]),
      Module.concat(["Oban"]),
      Module.concat(["Oban.Plugins.Cron"]),
      Module.concat(["Phoenix.PubSub"]),
      Module.concat(["Supervisor"]),
      Lagrange.Platform.Supervisor,
      Lagrange.Platform.PubSub,
      @test_repo,
      Module.concat(["TestRepo"]),
      Lagrange.Tenancy.FairEngine,
      @engine,
      Module.concat(["Lagrange.Engine.Config"]),
      Module.concat(["Lagrange.Engine.Supervisor"]),
      Module.concat(["Lagrange.Engine.TestSupervisor"]),
      Module.concat(["Lagrange.Storage.Extension"])
    ]
    @derived_by_kit ~w(migrations template build after repos sandbox storage)a

    @doc """
    Applies the move. `defaults` is what the installed packages answer unless given.
    """
    @spec migrate(Igniter.t(), defaults() | nil) :: Igniter.t()
    def migrate(igniter, defaults \\ nil) do
      {igniter, products} = Upgrade.products(igniter)

      case products do
        [product | _] ->
          connect(igniter, product, defaults || installed_defaults())

        [] ->
          Igniter.add_notice(
            igniter,
            "No module in lib/ uses `Lagrange.Product`, so the connection stays as it is."
          )
      end
    end

    defp connect(igniter, product, defaults) do
      repo = repo(igniter)

      igniter
      |> declare_facts(product)
      |> prune_config(repo, defaults)
      |> name_repo(repo)
      |> rewrite_application(product)
      |> rewrite_helpers(product)
      |> rename_test_repo(repo)
      |> runtime_call(product)
      |> report_role(repo)
    end

    defp config_paths(igniter) do
      for source <- Rewrite.sources(igniter.rewrite),
          path = Rewrite.Source.get(source, :path),
          path =~ ~r{(^|/)config/[^/]+\.exs$},
          do: path
    end

    defp env_file(path), do: Path.basename(path, ".exs")

    defp quoted(igniter, path),
      do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:quoted)

    # `config app, key, value` and `config app, key: value`, as `{app, key, value_node}`.
    defp config_rows({:config, _, [app, key, value]}),
      do: with({:ok, app} <- literal(app), {:ok, key} <- literal(key), do: [{app, key, value}])

    defp config_rows({:config, _, [app, pairs]}) do
      with {:ok, app} <- literal(app),
           [_ | _] = pairs <- pairs(pairs) do
        for {key, value} <- pairs, {:ok, key} <- [literal(key)], do: {app, key, value}
      end
    end

    defp config_rows(_node), do: []

    defp all_rows(igniter, paths) do
      for path <- paths,
          {_quoted, rows} =
            Macro.prewalk(quoted(igniter, path), [], fn node, acc ->
              {node, acc ++ List.wrap(rows(node))}
            end),
          {app, key, value} <- rows,
          do: {path, app, key, value}
    end

    defp rows(node) do
      case config_rows(node) do
        rows when is_list(rows) -> rows
        _not_literal -> []
      end
    end

    defp declare_facts(igniter, product) do
      paths = Enum.reject(config_paths(igniter), &(env_file(&1) in ["test", "runtime"]))

      facts =
        for {_path, app, key, value} <- all_rows(igniter, paths),
            {option, node} <- pairs(value),
            {:ok, option} <- [literal(option)],
            target = @facts[{app, key, option}],
            do: {target, node}

      igniter =
        Enum.reduce(paths, igniter, &prune(&2, &1, fn place, _node -> @facts[place] != nil end))

      facts
      |> Enum.reduce(igniter, fn {target, node}, igniter ->
        Spark.Igniter.set_option(igniter, product, target, node, &{:ok, Zipper.replace(&1, node)})
      end)
      |> move_payments(product)
    end

    defp move_payments(igniter, product) do
      {:ok, igniter, _module, stated} = Spark.Igniter.find(igniter, product, &stated_payments/2)

      case stated do
        {:ok, node} ->
          igniter
          |> Igniter.Project.Module.find_and_update_module!(product, fn zipper ->
            {:ok, drop_payments(zipper)}
          end)
          |> Spark.Igniter.set_option(product, [:billing, :payments], node)

        :none ->
          igniter
      end
    end

    defp stated_payments(_module, zipper) do
      with {:ok, body} <- identity_body(zipper),
           {:ok, call} <-
             Igniter.Code.Function.move_to_function_call_in_current_scope(body, :payments, 1),
           {:ok, argument} <- Igniter.Code.Function.move_to_nth_argument(call, 0) do
        {:ok, {:ok, Zipper.node(argument)}}
      else
        _not_stated -> {:ok, :none}
      end
    end

    defp drop_payments(zipper) do
      with {:ok, body} <- identity_body(zipper),
           {:ok, call} <-
             Igniter.Code.Function.move_to_function_call_in_current_scope(body, :payments, 1) do
        Zipper.remove(call)
      else
        _not_stated -> zipper
      end
    end

    defp identity_body(zipper) do
      with {:ok, zipper} <-
             Igniter.Code.Function.move_to_function_call_in_current_scope(zipper, :identity, 1) do
        Igniter.Code.Common.move_to_do_block(zipper)
      end
    end

    defp prune_config(igniter, repo, defaults) do
      Enum.reduce(config_paths(igniter), igniter, fn path, igniter ->
        prune(igniter, path, &default_equal?(&1, &2, env_file(path), repo, defaults))
      end)
    end

    defp default_equal?(place, node, env, repo, defaults) do
      former?(place) or repo_connection?(place, env, repo) or equal?(place, node, env, defaults)
    end

    defp former?({_app, :start_platform?}), do: true
    defp former?({app, key}), do: {app, key} in @former_keys
    defp former?(_place), do: false

    defp repo_connection?({_app, key, option}, "test", repo)
         when key == repo and not is_nil(repo),
         do: option in @suite_connects

    defp repo_connection?(_place, _env, _repo), do: false

    defp equal?(place, node, env, defaults) do
      case literal(node) do
        {:ok, value} ->
          same?(place, Map.fetch(defaults.shipped, place), value) or
            (env == "test" and same?(place, Map.fetch(defaults.suite, place), value))

        :error ->
          false
      end
    end

    defp same?({_app, :ash_domains}, {:ok, default}, value),
      do: Enum.sort(default) == Enum.sort(List.wrap(value))

    defp same?(_place, {:ok, default}, value), do: default == value
    defp same?(_place, :error, _value), do: false

    # Removes each key or option `drop?` answers true for, and any `if` it leaves empty.
    defp prune(igniter, path, drop?) do
      Igniter.update_elixir_file(igniter, path, fn zipper ->
        pruned =
          zipper
          |> Zipper.topmost_root()
          |> Macro.postwalk(&prune_node(&1, drop?))
          |> Macro.postwalk(&sweep/1)

        {:ok, Zipper.zip(pruned)}
      end)
    end

    defp prune_node({:config, meta, [app, key, value]} = node, drop?) do
      with {:ok, app_name} <- literal(app),
           {:ok, key_name} <- literal(key) do
        case prune_value(app_name, key_name, value, drop?) do
          :gone -> empty()
          {:kept, ^value} -> node
          {:kept, kept} -> {:config, meta, [app, key, kept]}
        end
      else
        _not_literal -> node
      end
    end

    defp prune_node({:config, meta, [app, pairs]} = node, drop?) do
      with {:ok, app_name} <- literal(app),
           [_ | _] = held <- pairs(pairs) do
        kept =
          Enum.flat_map(held, fn {key, value} = pair ->
            case literal(key) do
              {:ok, key_name} ->
                case prune_value(app_name, key_name, value, drop?) do
                  :gone -> []
                  {:kept, kept} -> [{key, kept}]
                end

              _not_literal ->
                [pair]
            end
          end)

        cond do
          kept == held -> node
          kept == [] -> empty()
          true -> {:config, meta, [app, kept]}
        end
      else
        _not_literal -> node
      end
    end

    defp prune_node(node, _drop?), do: node

    defp prune_value(app, key, value, drop?) do
      if drop?.({app, key}, value) do
        :gone
      else
        case pairs(value) do
          [] -> {:kept, value}
          held -> prune_options(app, key, value, held, drop?)
        end
      end
    end

    defp prune_options(app, key, value, held, drop?) do
      kept =
        Enum.reject(held, fn {option, node} ->
          case literal(option) do
            {:ok, name} -> drop?.({app, key, name}, node)
            _not_literal -> false
          end
        end)

      cond do
        kept == held -> {:kept, value}
        kept == [] -> :gone
        true -> {:kept, rebuild(value, kept)}
      end
    end

    defp rebuild({:__block__, meta, [_list]}, kept), do: {:__block__, meta, [kept]}
    defp rebuild(_list, kept), do: kept

    defp pairs({:__block__, _, [list]}), do: pairs(list)

    defp pairs([_ | _] = list) do
      if Enum.all?(list, &match?({{:__block__, _, [key]}, _} when is_atom(key), &1)),
        do: list,
        else: []
    end

    defp pairs(_value), do: []

    defp empty, do: {:__block__, [lagrange_pruned: true], []}

    defp sweep({:__block__, meta, statements}) when is_list(statements) do
      case Enum.reject(statements, &pruned?/1) do
        [] when statements != [] -> empty()
        kept -> {:__block__, meta, kept}
      end
    end

    defp sweep({:if, _, [_condition, [{_do, body}]]} = node),
      do: if(pruned?(body), do: empty(), else: node)

    defp sweep(node), do: node

    defp pruned?({:__block__, meta, []}), do: meta[:lagrange_pruned] == true
    defp pruned?(_node), do: false

    defp literal({:__block__, _, [value]}), do: literal(value)
    defp literal({:__aliases__, _, parts}), do: alias_literal(parts)
    defp literal({left, right}), do: literal_list([left, right], &List.to_tuple/1)
    defp literal({:{}, _, items}), do: literal_list(items, &List.to_tuple/1)
    defp literal({:%{}, _, pairs}), do: literal_list(pairs, &Map.new/1)
    defp literal({_form, _meta, _args}), do: :error
    defp literal(list) when is_list(list), do: literal_list(list, & &1)
    defp literal(value), do: {:ok, value}

    defp alias_literal(parts) do
      if Enum.all?(parts, &is_atom/1), do: {:ok, Module.concat(parts)}, else: :error
    end

    defp literal_list(items, build) do
      items
      |> Enum.reduce_while([], fn item, acc ->
        case literal(item) do
          {:ok, value} -> {:cont, [value | acc]}
          :error -> {:halt, :error}
        end
      end)
      |> case do
        :error -> :error
        values -> {:ok, build.(Enum.reverse(values))}
      end
    end

    defp repo(igniter) do
      rows = all_rows(igniter, config_paths(igniter))

      Enum.find_value(rows, fn
        {_path, _app, :ecto_repos, node} ->
          case literal(node) do
            {:ok, [repo | _]} -> repo
            _other -> nil
          end

        _row ->
          nil
      end)
    end

    defp name_repo(igniter, nil), do: igniter

    defp name_repo(igniter, repo) do
      Igniter.Project.Config.configure(igniter, "config.exs", :lagrange_kernel, [:repo], repo)
    end

    defp rename_test_repo(igniter, nil), do: igniter

    defp rename_test_repo(igniter, repo) do
      naming =
        for source <- Rewrite.sources(igniter.rewrite),
            Rewrite.Source.get(source, :content) =~ inspect(@test_repo),
            do: Rewrite.Source.get(source, :path)

      Enum.reduce(naming, Upgrade.rename(igniter, [{@test_repo, repo}]), fn path, igniter ->
        Igniter.update_elixir_file(igniter, path, fn zipper ->
          {:ok,
           zipper |> Zipper.topmost_root() |> Macro.postwalk(&one_checkout/1) |> Zipper.zip()}
        end)
      end)
    end

    # Two repos were checked out side by side, and now they are one.
    defp one_checkout({:__block__, meta, statements}) when is_list(statements),
      do: {:__block__, meta, Enum.dedup_by(statements, &checkout_of/1)}

    defp one_checkout(node), do: node

    defp checkout_of(statement) do
      text = if is_tuple(statement), do: Sourceror.to_string(statement), else: statement
      if is_binary(text) and text =~ "Sandbox.checkout(", do: text, else: make_ref()
    end

    defp rewrite_application(igniter, product) do
      sources =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            path =~ ~r{(^|/)(?:lib|test)/.+\.exs?$},
            Rewrite.Source.get(source, :content) =~ @former_call,
            do: path

      sources
      |> Enum.reduce(igniter, fn path, igniter ->
        where = if path =~ ~r{(^|/)test/}, do: :test, else: :lib

        igniter
        |> Igniter.update_elixir_file(path, fn zipper ->
          rewritten =
            zipper
            |> Zipper.topmost_root()
            |> Macro.postwalk(&former_call(&1, product, where))
            |> Macro.postwalk(&sweep/1)

          {:ok, Zipper.zip(rewritten)}
        end)
        |> Igniter.update_file(path, fn source ->
          Rewrite.Source.update(source, :content, fn content ->
            content
            |> boot_for_real(product)
            |> String.replace(
              "#{@platform_app_name}.oban_config/",
              "Lagrange.Platform.oban_config/"
            )
            |> drop_unused_alias()
          end)
        end)
      end)
      |> name_former_calls(sources, product)
    end

    # A test that boots the application in another VM asked for the platform by this key. There
    # the suite's config is what the kit would have written.
    defp boot_for_real(content, product) do
      Regex.replace(@start_for_real, content, fn _line, app ->
        "Lagrange.Platform.Suite.prepare(#{inspect(product)}, app: :#{app})"
      end)
    end

    defp drop_unused_alias(content) do
      if content |> String.replace(@application_alias, "") |> String.contains?("Application."),
        do: content,
        else: String.replace(content, @application_alias, "")
    end

    defp former_call({:if, _, [gate, [{_do, body} | _else]]} = node, _product, _where) do
      if gates_platform?(gate), do: body, else: node
    end

    defp former_call({:=, _, [{:__block__, _, [:ok]}, call]} = node, _product, :lib) do
      if pruned?(call), do: call, else: node
    end

    defp former_call(
           {{:., dot, [{:__aliases__, meta, parts}, name]}, call, args} = node,
           product,
           where
         )
         when parts in [@platform_application, [:Application]] do
      case {name, args, where} do
        {:boot!, [], :lib} ->
          empty()

        {:boot!, [], :test} ->
          {{:., dot, [{:__aliases__, meta, @platform_application}, :verify!]}, call, []}

        {:children, [_repo, _domains | opts], _where} ->
          platform_child(product, opts)

        {:oban_config, _args, _where} ->
          {{:., dot, [{:__aliases__, meta, [:Lagrange, :Platform]}, :oban_config]}, call, args}

        _other ->
          node
      end
    end

    defp former_call(node, _product, _where), do: node

    defp gates_platform?(gate) do
      {_gate, found?} =
        Macro.prewalk(gate, false, fn
          {:__block__, _, [:start_platform?]} = node, _found -> {node, true}
          node, found -> {node, found}
        end)

      found?
    end

    defp platform_child(product, opts) do
      options =
        case opts do
          [] ->
            ""

          [keyword] ->
            ", " <> (keyword |> Sourceror.to_string() |> String.trim("[") |> String.trim("]"))
        end

      Sourceror.parse_string!("[{Lagrange.Platform, product: #{inspect(product)}#{options}}]")
    end

    defp name_former_calls(igniter, paths, product) do
      Enum.reduce(paths, igniter, fn path, igniter ->
        content = igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

        case Regex.run(@former_call, content) do
          nil ->
            igniter

          [call | _] ->
            Igniter.add_notice(
              igniter,
              "#{path} still names `#{call}`. Supervise `{Lagrange.Platform, product: " <>
                "#{inspect(product)}}` instead: it runs the boot checks and starts the platform."
            )
        end
      end)
    end

    defp rewrite_helpers(igniter, product) do
      helpers =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            path =~ ~r{^(?:apps/[^/]+/)?test/test_helper\.exs$},
            do: path

      Enum.reduce(helpers, igniter, fn path, igniter ->
        igniter
        |> rewrite_helper(path, product)
        |> test_alias(
          path
          |> Path.dirname()
          |> Path.dirname()
          |> Path.join("mix.exs")
          |> Path.relative_to(".")
        )
      end)
    end

    defp rewrite_helper(igniter, path, product) do
      source = Rewrite.source!(igniter.rewrite, path)

      case helper_call(Rewrite.Source.get(source, :quoted)) do
        nil ->
          igniter

        call ->
          case start_options(call) do
            {:ok, kept} ->
              text = helper_text(product, kept, Rewrite.Source.get(source, :quoted))

              Igniter.update_file(igniter, path, &Rewrite.Source.update(&1, :content, text))
              |> Igniter.format([path])

            :own_after ->
              Igniter.add_notice(
                igniter,
                "#{path} starts more than the platform in its `after:`. Move it to " <>
                  "`LagrangeTestKit.start_platform(product: #{inspect(product)}, after: fun)` by hand."
              )
          end
      end
    end

    defp helper_call(quoted) do
      {_quoted, call} =
        Macro.prewalk(quoted, nil, fn
          {{:., _, [{:__aliases__, _, [:LagrangeTestKit]}, :start]}, _, _} = node, nil ->
            {node, node}

          node, found ->
            {node, found}
        end)

      call
    end

    defp start_options({_dot, _meta, args}) do
      options = args |> List.first([]) |> pairs()

      if hand_tree_only?(options) do
        {:ok,
         Enum.reject(options, fn {key, _node} ->
           literal(key) in Enum.map(@derived_by_kit, &{:ok, &1})
         end)}
      else
        :own_after
      end
    end

    defp hand_tree_only?(options) do
      after_fun =
        Enum.find_value(options, fn {key, node} -> literal(key) == {:ok, :after} && node end)

      {_node, names} =
        Macro.prewalk(after_fun, [], fn
          {:__aliases__, _, parts} = node, acc -> {node, [parts | acc]}
          node, acc -> {node, acc}
        end)

      Enum.all?(names, &(Module.concat(&1) in @hand_tree))
    end

    defp helper_text(product, kept, quoted) do
      options =
        for {key, node} <- kept do
          {:ok, name} = literal(key)
          "#{name}: #{Sourceror.to_string(node)}"
        end

      call =
        "LagrangeTestKit.start_platform(" <>
          Enum.join(["product: #{inspect(product)}" | options], ", ") <> ")"

      Enum.join(other_statements(quoted) ++ [call], "\n") <> "\n"
    end

    defp other_statements({:__block__, _, statements}) do
      for statement <- statements,
          not match?({:alias, _, _}, statement),
          not match?({:=, _, _}, statement),
          helper_call(statement) == nil,
          do: Sourceror.to_string(statement)
    end

    defp other_statements(_single), do: []

    defp test_alias(igniter, mix_path) do
      igniter = Igniter.include_existing_file(igniter, mix_path, required?: false)

      if Igniter.exists?(igniter, mix_path) do
        Igniter.update_elixir_file(igniter, mix_path, &{:ok, write_alias(&1)})
      else
        igniter
      end
    end

    defp write_alias(zipper) do
      case aliases_list(zipper) do
        {:ok, list} -> put_test(list)
        :error -> add_aliases(zipper)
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
      with {:ok, list} <- project_list(zipper),
           {:ok, zipper} <-
             Igniter.Code.Keyword.set_keyword_key(
               list,
               :aliases,
               Sourceror.parse_string!(~s|[test: "test --no-start"]|),
               &{:ok, &1}
             ) do
        zipper
      else
        _unreadable -> zipper
      end
    end

    defp put_test(list) do
      {:ok, zipper} =
        Igniter.Code.Keyword.set_keyword_key(list, :test, "test --no-start", fn value ->
          {:ok, starting_none(value)}
        end)

      zipper
    end

    defp starting_none(zipper) do
      case Zipper.node(zipper) do
        {:__block__, meta, ["test" <> _ = command]} ->
          Zipper.replace(zipper, {:__block__, meta, [no_start(command)]})

        {:__block__, meta, [commands]} when is_list(commands) ->
          Zipper.replace(zipper, {:__block__, meta, [Enum.map(commands, &no_start_node/1)]})

        _a_function ->
          zipper
      end
    end

    defp no_start_node({:__block__, meta, ["test" <> _ = command]}),
      do: {:__block__, meta, [no_start(command)]}

    defp no_start_node(node), do: node

    defp no_start(command) do
      if command =~ "--no-start", do: command, else: command <> " --no-start"
    end

    defp runtime_call(igniter, product) do
      path = "config/runtime.exs"

      call =
        "for {app, opts} <- Lagrange.Product.Runtime.config(#{inspect(product)}, config_env()),
    do: config(app, opts)"

      igniter = Igniter.include_or_create_file(igniter, path, "import Config\n")

      Igniter.update_file(igniter, path, fn source ->
        Rewrite.Source.update(source, :content, fn content ->
          if content =~ "Lagrange.Product.Runtime.config",
            do: content,
            else:
              String.replace(content, "import Config\n", "import Config\n\n#{call}\n",
                global: false
              )
        end)
      end)
    end

    defp report_role(igniter, nil), do: igniter

    defp report_role(igniter, repo) do
      rows = all_rows(igniter, config_paths(igniter))
      app = Enum.find_value(rows, fn {_path, app, key, _node} -> key == repo && app end)
      role = app && Names.derive(app).role

      held =
        for {_path, _app, ^repo, node} <- rows,
            {option, value} <- pairs(node),
            literal(option) == {:ok, :username},
            {:ok, username} <- [literal(value)],
            username != role,
            do: username

      Enum.reduce(Enum.uniq(held), igniter, fn username, igniter ->
        Igniter.add_notice(
          igniter,
          "#{inspect(repo)} connects as `#{username}`, and the name table says `#{role}`. " <>
            "`mix lagrange.db.roles` creates the role. A local database's tables move with " <>
            "`REASSIGN OWNED BY #{username} TO #{role};`, once per database."
        )
      end)
    end

    defp installed_defaults do
      apps = for {app, _path} <- Mix.Project.deps_paths(), do: app
      Enum.each(apps, &Application.load/1)

      %{
        shipped: places(for app <- apps, {key, value} <- shipped(app), do: {app, key, value}),
        suite: places(Enum.flat_map(contributors(), &suite_rows/1))
      }
    end

    defp contributors do
      for kind <- [:always, :default, :optional],
          extension <- Lagrange.Platform.Config.installed_extensions(kind),
          Code.ensure_loaded?(extension),
          do: extension
    end

    defp suite_rows(extension),
      do: extension |> Lagrange.Extension.get(:suite) |> Keyword.get(:config, [])

    defp shipped(app) do
      with path when is_list(path) <- :code.where_is_file(~c"#{app}.app"),
           {:ok, [{:application, ^app, spec}]} <- :file.consult(path) do
        Keyword.get(spec, :env, [])
      else
        _not_found -> []
      end
    end

    defp places(rows) do
      for {app, key, value} <- rows, place <- places(app, key, value), into: %{}, do: place
    end

    defp places(app, key, value) do
      if Keyword.keyword?(value) and value != [] do
        [{{app, key}, value} | for({option, held} <- value, do: {{app, key, option}, held})]
      else
        [{{app, key}, value}]
      end
    end
  end
end
