if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade.Connection do
    @moduledoc """
    Moves a product to the one connection. Its wiring facts move from config to its
    definition (`platform/FR-102`), each key equal to a package's default goes
    (`platform/FR-079`), its `Application` starts `Lagrange.Platform` (`platform/FR-086`), its
    test helper moves to the kit's one entry (`testing/FR-920`), and its `runtime.exs` reads the
    name table (`platform/FR-087`). What it cannot prove redundant stays, and what it cannot
    rewrite fails the upgrade with its file and line (`platform/FR-090`).
    """

    alias Lagrange.Product.Info
    alias Lagrange.Product.Names
    alias Lagrange.Product.Upgrade
    alias Lagrange.Product.Upgrade.ConfigPrune
    alias Lagrange.Product.Upgrade.Defaults
    alias Lagrange.Product.Upgrade.TestHelper
    alias Sourceror.Zipper

    @engine Module.concat(["Lagrange.Engine"])
    @facts %{
      {:lagrange_engine, @engine, :pipelines} => [:engine, :pipelines],
      {:lagrange_engine, @engine, :event_sinks} => [:engine, :event_sinks],
      {:lagrange_kernel, Lagrange.Tenancy.Lifecycle, :participants} => [:tenancy, :participants],
      {:lagrange_kernel, Lagrange.Platform, :product_name} => [:identity, :name]
    }
    @test_repo Module.concat(["Lagrange.Platform.TestRepo"])
    @platform_application [:Lagrange, :Platform, :Application]
    @platform_app_name "Lagrange.Platform.Application"
    @former_functions ~w(boot! children oban_config)a
    @env_readers ~w(get_env fetch_env!)a
    @application_alias ~r/^\s*alias Lagrange\.Platform\.Application\n/m
    @start_for_real ~r/Application\.put_env\(:(\w+), :start_platform\?, true\)/

    @doc """
    Applies the move. `defaults` is what the installed packages answer unless given.
    """
    @spec migrate(Igniter.t(), ConfigPrune.tables() | nil) :: Igniter.t()
    def migrate(igniter, defaults \\ nil) do
      {igniter, products} = Upgrade.products(igniter)
      named = named_product(igniter)

      case {products, named in products} do
        {[], _named?} ->
          Igniter.add_notice(
            igniter,
            "No module in lib/ uses `Lagrange.Product`, so the connection stays as it is."
          )

        {[product], _named?} ->
          connect(igniter, product, defaults || Defaults.installed(product))

        {_many, true} ->
          connect(igniter, named, defaults || Defaults.installed(named))

        {many, false} ->
          Igniter.add_issue(igniter, several_products(igniter, many))
      end
    end

    defp named_product(igniter) do
      Enum.find_value(rows(igniter), fn
        %{app: :lagrange_kernel, key: :product, node: node} ->
          case ConfigPrune.literal(node) do
            {:ok, product} -> product
            :error -> nil
          end

        _row ->
          nil
      end)
    end

    defp several_products(igniter, products) do
      places = Enum.map(products, &place(igniter, &1))

      "#{Enum.join(places, ", ")} each use `Lagrange.Product`. Name the one this upgrade " <>
        "connects with `config :lagrange_kernel, product: MyApp.Product`."
    end

    defp connect(igniter, product, defaults) do
      {igniter, repo} = repo(igniter)

      {helped, on_kit?} =
        igniter |> report_role(product, repo) |> TestHelper.migrate(product, repo)

      helped
      |> declare_facts(product)
      |> prune_config(product, repo, defaults, on_kit?)
      |> name_repo(repo)
      |> rewrite_application(product, repo)
      |> rename_test_repo(repo)
      |> runtime_call(product)
    end

    defp rows(igniter, repo \\ nil), do: igniter |> ConfigPrune.read(repo) |> ConfigPrune.rows()

    defp root_files(igniter), do: igniter |> ConfigPrune.read() |> Map.get("config", %{})

    defp declare_facts(igniter, product) do
      files = root_files(igniter)

      {moved, unfinished} =
        files
        |> Map.drop(["test.exs", "runtime.exs"])
        |> Enum.flat_map(fn {_file, items} -> for %{app: _} = row <- items, do: row end)
        |> fact_places()
        |> Enum.map(&fact(&1, files))
        |> Enum.split_with(&match?({:move, _place, _node}, &1))

      places = MapSet.new(moved, &elem(&1, 1))

      igniter =
        for({:issue, message} <- unfinished, do: message)
        |> Enum.reduce(igniter, &Igniter.add_issue(&2, &1))

      igniter =
        files
        |> Map.drop(["test.exs", "runtime.exs"])
        |> Map.keys()
        |> Enum.reduce(igniter, fn file, igniter ->
          ConfigPrune.remove(igniter, Path.join("config", file), fn _line, place, _node ->
            MapSet.member?(places, place)
          end)
        end)

      moved
      |> Enum.reduce(igniter, fn {:move, place, node}, igniter ->
        Spark.Igniter.set_option(
          igniter,
          product,
          @facts[place],
          node,
          &{:ok, Zipper.replace(&1, node)}
        )
      end)
      |> move_payments(product)
    end

    defp fact_places(rows) do
      Enum.uniq(
        for %{app: app, key: key, node: node} <- rows,
            {option, _value} <- ConfigPrune.pairs(node),
            {:ok, option} <- [ConfigPrune.literal(option)],
            place = {app, key, option},
            Map.has_key?(@facts, place),
            do: place
      )
    end

    # A fact moves when every environment the definition now answers reads the one literal. A suite
    # with no row of its own reads the definition, so its silence is no difference.
    defp fact(place, files) do
      base = Map.drop(files, ["test.exs", "runtime.exs"])

      sites =
        for env <-
              base
              |> ConfigPrune.envs()
              |> Enum.reject(&(&1 == :test and own_test?(files, place))),
            node = effective(base, env, place),
            not (env == :test and is_nil(node)),
            do: node

      case sites |> Enum.map(&value_of/1) |> Enum.uniq() do
        [{:ok, _value}] -> {:move, place, hd(sites)}
        _differ -> {:issue, unmoved_fact(files, place)}
      end
    end

    defp own_test?(files, place), do: fact_rows(Map.get(files, "test.exs", []), place) != []

    defp effective(base, env, place) do
      base
      |> ConfigPrune.sequence(env)
      |> Enum.flat_map(&if ConfigPrune.active?(&1, env), do: option_nodes(&1, place), else: [])
      |> List.last()
    end

    defp fact_rows(items, place) do
      for %{app: _} = row <- items, _node <- option_nodes(row, place), do: row
    end

    defp option_nodes(row, {app, key, option} = place) do
      cond do
        row.app != app or row.key != key ->
          []

        :maybe in row.gate ->
          [{:unknown_gate, place}]

        true ->
          for {name, node} <- ConfigPrune.pairs(row.node),
              ConfigPrune.literal(name) == {:ok, option},
              do: node
      end
    end

    defp value_of(nil), do: :unset
    defp value_of({:unknown_gate, _place}), do: :unreadable

    defp value_of(node) do
      case ConfigPrune.literal(node) do
        {:ok, value} -> {:ok, value}
        :error -> :unreadable
      end
    end

    defp unmoved_fact(files, {_app, _key, option} = place) do
      lines =
        for {_file, items} <- files,
            %{path: path, line: line} <-
              fact_rows(items, place) |> Enum.concat(gated(items, place)),
            uniq: true,
            do: "#{path}:#{line}"

      "#{Enum.join(Enum.sort(lines), ", ")} set `#{option}` differently between environments, " <>
        "or to a value only config can hold, and the product definition holds one value. " <>
        "Settle it by hand."
    end

    defp gated(items, {app, key, _option}) do
      for %{app: ^app, key: ^key, gate: gate} = row <- items, :maybe in gate, do: row
    end

    defp move_payments(igniter, product) do
      with {:ok, igniter, _module, stated} <-
             Spark.Igniter.find(igniter, product, &stated_payments/2),
           {:ok, igniter, _module, billed} <-
             Spark.Igniter.find(igniter, product, &billed_payments/2) do
        settle_payments(igniter, product, stated, billed)
      else
        {:error, igniter} ->
          Igniter.add_issue(
            igniter,
            "#{place(igniter, product)} could not be read, so its `identity` was not checked " <>
              "for `payments`. Move `payments` to `billing` by hand."
          )
      end
    end

    defp settle_payments(igniter, _product, :none, _billed), do: igniter

    defp settle_payments(igniter, product, {:ok, node}, :none) do
      igniter
      |> drop_identity_payments(product)
      |> Spark.Igniter.set_option(product, [:billing, :payments], node)
    end

    defp settle_payments(igniter, product, {:ok, node}, {:ok, held}) do
      if Sourceror.to_string(held) == Sourceror.to_string(node) do
        drop_identity_payments(igniter, product)
      else
        Igniter.add_issue(
          igniter,
          "#{path_of(igniter, product)}:#{Sourceror.get_line(node, 1)} names one provider in " <>
            "`identity` and another in `billing`. Keep one in `billing` by hand."
        )
      end
    end

    defp path_of(igniter, module) do
      {:ok, {_igniter, source, _zipper}} = Igniter.Project.Module.find_module(igniter, module)
      source.path
    end

    defp place(igniter, module) do
      {:ok, {_igniter, source, zipper}} = Igniter.Project.Module.find_module(igniter, module)
      "#{source.path}:#{Sourceror.get_line(Zipper.node(zipper), 1)}"
    end

    defp drop_identity_payments(igniter, product) do
      Igniter.Project.Module.find_and_update_module!(igniter, product, fn zipper ->
        {:ok, drop_payments(zipper)}
      end)
    end

    defp stated_payments(_module, zipper), do: payments_in(zipper, :identity)
    defp billed_payments(_module, zipper), do: payments_in(zipper, :billing)

    defp payments_in(zipper, section) do
      with {:ok, body} <- section_body(zipper, section),
           {:ok, call} <-
             Igniter.Code.Function.move_to_function_call_in_current_scope(body, :payments, 1),
           {:ok, argument} <- Igniter.Code.Function.move_to_nth_argument(call, 0) do
        {:ok, {:ok, Zipper.node(argument)}}
      else
        _not_stated -> {:ok, :none}
      end
    end

    defp drop_payments(zipper) do
      with {:ok, body} <- section_body(zipper, :identity),
           {:ok, call} <-
             Igniter.Code.Function.move_to_function_call_in_current_scope(body, :payments, 1) do
        Zipper.remove(call)
      else
        _not_stated -> zipper
      end
    end

    defp section_body(zipper, section) do
      with {:ok, zipper} <-
             Igniter.Code.Function.move_to_function_call_in_current_scope(zipper, section, 1) do
        Igniter.Code.Common.move_to_do_block(zipper)
      end
    end

    defp prune_config(igniter, product, repo, defaults, on_kit?) do
      tables = with_suite(defaults, igniter, product, repo, on_kit?)
      redundant = ConfigPrune.redundant(igniter, tables, repo)
      {igniter, former} = former_rows(igniter, repo)

      igniter
      |> ConfigPrune.read(repo)
      |> Enum.flat_map(fn {dir, files} -> Enum.map(Map.keys(files), &Path.join(dir, &1)) end)
      |> Enum.reduce(igniter, fn path, igniter ->
        ConfigPrune.remove(igniter, path, fn line, place, _node ->
          MapSet.member?(redundant, {path, line, place}) or
            MapSet.member?(former, {path, line, place})
        end)
      end)
    end

    # What a suite on the kit gets. A suite off the kit gets none of it, so none of it is redundant.
    defp with_suite(defaults, _igniter, _product, _repo, false), do: %{defaults | suite: %{}}

    defp with_suite(defaults, _igniter, _product, nil, true), do: defaults

    defp with_suite(defaults, igniter, product, repo, true) do
      case repo_app(rows(igniter), repo) do
        nil ->
          defaults

        app ->
          names = names(product, app)

          connection = [
            username: names.role,
            password: "app",
            hostname: "localhost",
            port: 5432,
            database: names.test_database,
            pool: Module.concat(["Ecto.Adapters.SQL.Sandbox"]),
            pool_size: {Module.concat(["Lagrange.TestKit.PoolSize"]), :size, []}
          ]

          %{defaults | suite: Map.put(defaults.suite, {app, repo}, connection)}
      end
    end

    defp names(product, app) do
      if Code.ensure_loaded?(product) and function_exported?(product, :spark_dsl_config, 0),
        do: Names.derive(Names.app(product), Info.names(product)),
        else: Names.derive(app)
    end

    defp repo_app(rows, repo) do
      Enum.find_value(rows, fn %{app: app, key: key} -> key == repo && app end)
    end

    # The former wiring's rows. `start_platform?` was on everywhere but a suite, so only that goes.
    defp former_rows(igniter, repo) do
      Enum.reduce(rows(igniter), {igniter, MapSet.new()}, fn row, {igniter, former} ->
        case former_row(row, repo) do
          :none -> {igniter, former}
          :goes -> {igniter, MapSet.put(former, {row.path, row.line, {row.app, row.key}})}
          {:issue, message} -> {Igniter.add_issue(igniter, message), former}
        end
      end)
    end

    defp former_row(%{key: :start_platform?} = row, _repo) do
      case {ConfigPrune.literal(row.node), test_only?(row)} do
        {{:ok, true}, _test?} ->
          :goes

        {{:ok, false}, true} ->
          :goes

        _kept_off ->
          {:issue,
           "#{row.path}:#{row.line} turns the platform off outside a suite, or by a value the " <>
             "upgrade cannot read, and `Lagrange.Platform` has no such switch. Leave it out of " <>
             "that release's children by hand."}
      end
    end

    defp former_row(%{app: :lagrange_resource, key: :repo} = row, repo) do
      if repo && ConfigPrune.literal(row.node) in [{:ok, repo}, {:ok, @test_repo}] do
        :goes
      else
        {:issue,
         "#{row.path}:#{row.line} names the repo under `:lagrange_resource`, and the upgrade " <>
           "cannot tell it is the product's. Set `config :lagrange_kernel, repo: MyApp.Repo` by hand."}
      end
    end

    defp former_row(_row, _repo), do: :none

    defp test_only?(%{path: path, gate: gate}),
      do: Path.basename(path) == "test.exs" or {:in, [:test]} in gate

    # The repo the product states: the kernel's row, the former row, or its one `ecto_repos` entry.
    defp repo(igniter) do
      rows = rows(igniter)

      case stated_repo(rows, :lagrange_kernel, :repo) ||
             stated_repo(rows, :lagrange_resource, :repo) do
        nil -> ecto_repo(igniter, rows)
        repo -> {igniter, repo}
      end
    end

    defp stated_repo(rows, app, key) do
      Enum.find_value(rows, fn
        %{app: ^app, key: ^key, node: node} = row ->
          with false <- test_only?(row),
               {:ok, repo} when repo != @test_repo <- ConfigPrune.literal(node) do
            repo
          else
            _other -> nil
          end

        _row ->
          nil
      end)
    end

    defp ecto_repo(igniter, rows) do
      lists = for %{key: :ecto_repos} = row <- rows, do: row

      repos =
        for row <- lists,
            {:ok, repos} <- [ConfigPrune.literal(row.node)],
            repo <- List.wrap(repos),
            repo != @test_repo,
            uniq: true,
            do: repo

      unreadable = Enum.filter(lists, &(ConfigPrune.literal(&1.node) == :error))

      case {repos, unreadable, lists} do
        {_repos, _unreadable, []} ->
          {igniter, nil}

        {[repo], [], _lists} ->
          {igniter, repo}

        {_repos, _unreadable, [row | _]} ->
          {Igniter.add_issue(
             igniter,
             "#{row.path}:#{row.line} lists its repos in a way that names no one repo. " <>
               "Set `config :lagrange_kernel, repo: MyApp.Repo` by hand."
           ), nil}
      end
    end

    defp name_repo(igniter, nil), do: igniter

    defp name_repo(igniter, repo) do
      Igniter.Project.Config.configure_new(igniter, "config.exs", :lagrange_kernel, [:repo], repo)
    end

    defp rename_test_repo(igniter, repo) do
      naming =
        for source <- Rewrite.sources(igniter.rewrite),
            Rewrite.Source.get(source, :content) =~ inspect(@test_repo),
            do: Rewrite.Source.get(source, :path)

      if repo do
        Enum.reduce(naming, Upgrade.rename(igniter, [{@test_repo, repo}]), fn path, igniter ->
          Igniter.update_elixir_file(igniter, path, fn zipper ->
            {:ok,
             zipper |> Zipper.topmost_root() |> Macro.postwalk(&one_checkout/1) |> Zipper.zip()}
          end)
        end)
      else
        Enum.reduce(naming, igniter, fn path, igniter ->
          Igniter.add_issue(
            igniter,
            "#{path}:#{first_line(igniter, path, inspect(@test_repo))} names " <>
              "`#{inspect(@test_repo)}`, which names no product repo here. Name the repo by hand."
          )
        end)
      end
    end

    defp first_line(igniter, path, text) do
      igniter.rewrite
      |> Rewrite.source!(path)
      |> Rewrite.Source.get(:content)
      |> String.split("\n")
      |> Enum.find_index(&String.contains?(&1, text))
      |> Kernel.+(1)
    end

    # Two repos were checked out side by side, and now they are one.
    defp one_checkout({:__block__, meta, statements}) when is_list(statements),
      do: {:__block__, meta, Enum.dedup_by(statements, &checkout_of/1)}

    defp one_checkout(node), do: node

    defp checkout_of(statement) do
      text = if is_tuple(statement), do: Sourceror.to_string(statement), else: statement
      if is_binary(text) and text =~ "Sandbox.checkout(", do: text, else: make_ref()
    end

    defp rewrite_application(igniter, product, repo) do
      sources =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            path =~ ~r{(^|/)(?:lib|test)/.+\.exs?$},
            former_sites(Rewrite.Source.get(source, :quoted)) != [],
            do: path

      context = %{product: product, repo: repo, domains: domains(igniter)}

      sources
      |> Enum.reduce(igniter, fn path, igniter ->
        where = if path =~ ~r{(^|/)test/}, do: :test, else: :lib

        igniter
        |> Igniter.update_elixir_file(path, fn zipper ->
          rewritten =
            zipper
            |> Zipper.topmost_root()
            |> Macro.postwalk(&former_call(&1, Map.put(context, :where, where)))

          {:ok, Zipper.zip(rewritten)}
        end)
        |> Igniter.update_file(path, fn source ->
          Rewrite.Source.update(source, :content, fn content ->
            content
            |> boot_for_real(product, where)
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

    defp domains(igniter) do
      for %{key: :ash_domains, node: node} <- rows(igniter),
          {:ok, domains} <- [ConfigPrune.literal(node)],
          do: Enum.sort(List.wrap(domains))
    end

    # A test that boots the application in another VM asked for the platform by this key. There
    # the suite's config is what the kit would have written.
    defp boot_for_real(content, _product, :lib), do: content

    defp boot_for_real(content, product, :test) do
      Regex.replace(@start_for_real, content, fn _line, app ->
        "Lagrange.Platform.Suite.prepare(#{inspect(product)}, app: :#{app})"
      end)
    end

    defp drop_unused_alias(content) do
      if content |> String.replace(@application_alias, "") |> String.contains?("Application."),
        do: content,
        else: String.replace(content, @application_alias, "")
    end

    defp former_call({:if, _, [gate, clauses]} = node, _context) do
      with true <- platform_gate?(gate),
           {:ok, body} <- taken_branch(clauses) do
        body
      else
        _not_the_gate -> node
      end
    end

    defp former_call({:__block__, meta, [_, _ | _] = statements}, %{where: :lib}) do
      {leading, last} = Enum.split(statements, -1)
      {:__block__, meta, Enum.reject(leading, &boot_statement?/1) ++ last}
    end

    defp former_call(
           {{:., dot, [{:__aliases__, meta, parts}, name]}, call, args} = node,
           context
         )
         when parts in [@platform_application, [:Application]] do
      case {name, args, context.where} do
        {:boot!, [], :test} ->
          {{:., dot, [{:__aliases__, meta, @platform_application}, :verify!]}, call, []}

        {:children, [repo, domains | opts], _where} when length(opts) <= 1 ->
          if own_repo?(repo, context) and own_domains?(domains, context),
            do: platform_child(context.product, domains, opts),
            else: node

        {:oban_config, _args, _where} ->
          {{:., dot, [{:__aliases__, meta, [:Lagrange, :Platform]}, :oban_config]}, call, args}

        _other ->
          node
      end
    end

    defp former_call(node, _context), do: node

    defp boot_statement?({{:., _, [{:__aliases__, _, parts}, :boot!]}, _, []}),
      do: parts in [@platform_application, [:Application]]

    defp boot_statement?({:=, _, [{:__block__, _, [:ok]}, call]}), do: boot_statement?(call)
    defp boot_statement?(_statement), do: false

    defp platform_gate?({{:., _, [_module, name]}, _, [_app, key | rest]})
         when name in @env_readers do
      ConfigPrune.literal(key) == {:ok, :start_platform?} and
        (name == :fetch_env! or Enum.map(rest, &ConfigPrune.literal/1) == [{:ok, true}])
    end

    defp platform_gate?(_gate), do: false

    defp taken_branch([{_do, body}]), do: {:ok, body}

    defp taken_branch([{_do, body}, {_else, other}]) do
      if ConfigPrune.literal(other) in [{:ok, []}, {:ok, nil}, {:ok, :ok}],
        do: {:ok, body},
        else: :error
    end

    defp own_repo?(node, %{repo: repo}) do
      repo && ConfigPrune.literal(node) in [{:ok, repo}, {:ok, @test_repo}]
    end

    defp own_domains?({{:., _, [_module, name]}, _, [_app, key | _rest]}, _context)
         when name in @env_readers,
         do: ConfigPrune.literal(key) == {:ok, :ash_domains}

    defp own_domains?(node, %{domains: domains}) do
      case ConfigPrune.literal(node) do
        {:ok, list} when is_list(list) -> Enum.sort(list) in domains
        _other -> false
      end
    end

    defp platform_child(product, domains, opts) do
      held = "product: #{inspect(product)}, domains: #{Sourceror.to_string(domains)}"

      child =
        case opts do
          [] ->
            held

          [keyword] ->
            case ConfigPrune.pairs(keyword) do
              [] -> "[#{held} | #{Sourceror.to_string(keyword)}]"
              pairs -> Enum.join([held | Enum.map(pairs, &pair_text/1)], ", ")
            end
        end

      Sourceror.parse_string!("[{Lagrange.Platform, #{child}}]")
    end

    defp pair_text({key, node}) do
      {:ok, name} = ConfigPrune.literal(key)
      "#{name}: #{Sourceror.to_string(node)}"
    end

    defp name_former_calls(igniter, paths, product) do
      Enum.reduce(paths, igniter, fn path, igniter ->
        quoted = igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:quoted)

        Enum.reduce(former_sites(quoted), igniter, fn {line, call}, igniter ->
          Igniter.add_issue(
            igniter,
            "#{path}:#{line} still names `#{call}`. Supervise `{Lagrange.Platform, product: " <>
              "#{inspect(product)}}` instead: it runs the boot checks and starts the platform."
          )
        end)
      end)
    end

    # Each place a source still reaches the former wiring, by any alias or import of it.
    defp former_sites(quoted) do
      names = [[:Application], @platform_application | application_aliases(quoted)]
      imported? = application_imported?(quoted)

      quoted
      |> Macro.prewalker()
      |> Enum.flat_map(&former_site(&1, names, imported?))
      |> Enum.uniq()
    end

    defp former_site({{:., _, [{:__aliases__, _, parts}, name]}, meta, _args}, names, _imported?)
         when name in @former_functions do
      if parts in names, do: [{meta[:line], "#{Enum.join(parts, ".")}.#{name}"}], else: []
    end

    defp former_site({name, meta, args}, _names, true)
         when name in @former_functions and is_list(args),
         do: [{meta[:line], "#{name}"}]

    defp former_site({:__block__, meta, [:start_platform?]}, _names, _imported?),
      do: [{meta[:line], "start_platform?"}]

    defp former_site(_node, _names, _imported?), do: []

    defp application_aliases(quoted) do
      for {:alias, _, [{:__aliases__, _, @platform_application}, options]} <-
            Macro.prewalker(quoted),
          {_as, {:__aliases__, _, short}} <- List.wrap(options),
          do: short
    end

    defp application_imported?(quoted) do
      Enum.any?(Macro.prewalker(quoted), fn
        {:import, _, [{:__aliases__, _, @platform_application} | _]} -> true
        _node -> false
      end)
    end

    defp runtime_call(igniter, product) do
      path = "config/runtime.exs"
      igniter = Igniter.include_or_create_file(igniter, path, "import Config\n")
      source = Rewrite.source!(igniter.rewrite, path)
      quoted = Rewrite.Source.get(source, :quoted)

      cond do
        reads_table?(quoted) ->
          igniter

        line = import_config_line(quoted) ->
          call =
            "for {app, opts} <- Lagrange.Product.Runtime.config(#{inspect(product)}, config_env()),\n" <>
              "    do: config(app, opts)"

          igniter
          |> Igniter.update_file(path, fn source ->
            Rewrite.Source.update(source, :content, &insert_after(&1, line, call))
          end)
          |> Igniter.format([path])

        true ->
          Igniter.add_issue(
            igniter,
            "#{path}:1 has no top-level `import Config`, so the upgrade cannot place " <>
              "`Lagrange.Product.Runtime.config(#{inspect(product)}, config_env())`. Add it by hand."
          )
      end
    end

    defp reads_table?(quoted) do
      Enum.any?(Macro.prewalker(quoted), fn
        {{:., _, [{:__aliases__, _, [:Lagrange, :Product, :Runtime]}, :config]}, _, _} -> true
        _node -> false
      end)
    end

    defp import_config_line(quoted) do
      statements =
        case quoted do
          {:__block__, _, statements} -> statements
          single -> [single]
        end

      Enum.find_value(statements, fn
        {:import, meta, [{:__aliases__, _, [:Config]}]} -> meta[:line]
        _statement -> nil
      end)
    end

    defp insert_after(content, line, text) do
      {before, rest} = content |> String.split("\n") |> Enum.split(line)
      Enum.join(before ++ ["", text] ++ rest, "\n")
    end

    # Reported before pruning, since a row that stays and one that goes both tell this.
    defp report_role(igniter, _product, nil), do: igniter

    defp report_role(igniter, product, repo) do
      rows = rows(igniter)

      case repo_app(rows, repo) do
        nil ->
          igniter

        app ->
          role = names(product, app).role

          held =
            for %{key: ^repo, node: node, path: path, line: line} <- rows,
                {option, value} <- ConfigPrune.pairs(node),
                ConfigPrune.literal(option) == {:ok, :username},
                {:ok, username} <- [ConfigPrune.literal(value)],
                username != role,
                do: {path, line, username}

          Enum.reduce(held, igniter, fn {path, line, username}, igniter ->
            Igniter.add_notice(
              igniter,
              "#{path}:#{line} connects #{inspect(repo)} as `#{username}`, and the name table " <>
                "says `#{role}`. Declare the departure on the product definition, or delete the " <>
                "row: `mix lagrange.db.roles` creates the role, and a local database's tables " <>
                "move with `REASSIGN OWNED BY #{username} TO #{role};`, once per database."
            )
          end)
      end
    end
  end
end
