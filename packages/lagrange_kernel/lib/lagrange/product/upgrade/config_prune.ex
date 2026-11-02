if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade.ConfigPrune do
    # Reads a product's config files as the sequence each environment loads, and answers which
    # rows a package's default makes redundant (`platform/FR-079`). A row goes only when every
    # environment reads the same answer without it, so a row restoring a default over another
    # file's value stays. A row under a condition it cannot read keeps its key whole.
    @moduledoc false

    alias Sourceror.Zipper

    @typedoc "Where a config value sits: an application key, or one option under it."
    @type place :: {atom(), term()} | {atom(), term(), atom()}

    @typedoc """
    What a package answers when a product sets nothing. `shipped` is a package's `.app` env, by
    key, since a config row replaces such a key whole. `code` is a default in code, by key or
    option. `suite` is what only a suite gets, by key.
    """
    @type tables :: %{
            shipped: %{place() => term()},
            code: %{place() => term()},
            suite: %{place() => term()}
          }

    @typedoc "One `config` row of a file, under the conditions it sits in."
    @type row :: %{
            path: Path.t(),
            line: pos_integer(),
            gate: [{:in | :not_in, [atom()]} | :maybe],
            app: atom(),
            key: term(),
            node: Macro.t(),
            value: term()
          }

    @opaque_value :lagrange_opaque
    @connection ~w(username password hostname port database pool pool_size)a
    @connection_variables ~w(LAGRANGE_TEST_DB_USER LAGRANGE_TEST_DB_PASSWORD LAGRANGE_TEST_DB_HOST
                             LAGRANGE_TEST_DB_PORT LAGRANGE_TEST_DB_NAME LAGRANGE_DB_HOST
                             LAGRANGE_DB_PORT MIX_TEST_PARTITION)

    @doc "Each config directory's files, by file name, as the items they hold in order."
    @spec read(Igniter.t(), module() | nil) :: %{Path.t() => %{String.t() => [term()]}}
    def read(igniter, repo \\ nil) do
      sources =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            path =~ ~r{(^|/)config/[^/]+\.exs$},
            do: {path, Rewrite.Source.get(source, :quoted)}

      sources
      |> Enum.group_by(fn {path, _quoted} -> Path.dirname(path) end)
      |> Map.new(fn {dir, files} ->
        {dir,
         Map.new(files, fn {path, quoted} ->
           {Path.basename(path), read_node(quoted, [], path, repo)}
         end)}
      end)
    end

    @doc "Every row of the product's config directories."
    @spec rows(%{Path.t() => %{String.t() => [term()]}}) :: [row()]
    def rows(read) do
      for {_dir, files} <- read, {_file, items} <- files, %{app: _} = row <- items, do: row
    end

    @doc "The rows `env` loads from the directory's `files`, in the order it loads them."
    @spec sequence(%{String.t() => [term()]}, atom()) :: [row()]
    def sequence(files, env) do
      {rows, seen} = splice("config.exs", files, env, MapSet.new())
      env_file = "#{env}.exs"

      rows =
        if MapSet.member?(seen, env_file),
          do: rows,
          else: rows ++ elem(splice(env_file, files, env, seen), 0)

      rows ++ elem(splice("runtime.exs", files, env, MapSet.new()), 0)
    end

    @doc "Whether `row`'s conditions let `env` load it. An unreadable condition may."
    @spec active?(row(), atom()) :: boolean()
    def active?(%{gate: gate}, env), do: gate_allows?(gate, env)

    @doc "The environments a directory's files configure."
    @spec envs(%{String.t() => [term()]}) :: [atom()]
    def envs(files) do
      imported = for {_file, items} <- files, {:import, target, _gate} <- items, do: target

      others =
        for file <- Map.keys(files),
            file not in ["config.exs", "runtime.exs"],
            file not in imported,
            do: file |> Path.basename(".exs") |> String.to_atom()

      Enum.uniq([:dev, :test, :prod] ++ others)
    end

    @doc """
    The rows and options `tables` makes redundant, as `{path, line, place}`. Each is taken away
    in turn, last row first, and goes when no environment's answer at its key changes. A row
    loaded where a condition the upgrade cannot read also sets its key has no one answer, so it
    stays.
    """
    @spec redundant(Igniter.t(), tables(), module() | nil) :: MapSet.t()
    def redundant(igniter, tables, repo) do
      igniter
      |> read(repo)
      |> Enum.reduce(MapSet.new(), fn {_dir, files}, removed ->
        if unreadable?(files), do: removed, else: redundant_in(files, tables, removed)
      end)
    end

    defp unreadable?(files) do
      Enum.any?(files, fn {_file, items} ->
        Enum.any?(items, &(&1 == :opaque or match?({:import, :unknown, _gate}, &1)))
      end)
    end

    defp redundant_in(files, tables, removed) do
      envs = envs(files)
      loaded = Map.new(envs, &{&1, sequence(files, &1)})
      rows = for {_file, items} <- files, %{app: _} = row <- items, do: row

      rows
      |> Enum.reject(&undecided?(&1, loaded))
      |> Enum.sort_by(&{&1.path =~ ~r{/config\.exs$}, -&1.line})
      |> Enum.flat_map(&candidates(&1, tables))
      |> Enum.reduce(removed, fn candidate, removed ->
        with_it = MapSet.put(removed, candidate)
        place = key_place(candidate)

        if answers(loaded, place, removed, tables) ==
             answers(loaded, place, with_it, tables),
           do: with_it,
           else: removed
      end)
    end

    defp undecided?(row, loaded) do
      Enum.any?(loaded, fn {env, rows} ->
        active =
          Enum.filter(rows, &(active?(&1, env) and &1.app == row.app and &1.key == row.key))

        row in active and Enum.any?(active, &(:maybe in &1.gate))
      end)
    end

    defp key_place({_path, _line, {app, key, _option}}), do: {app, key}
    defp key_place({_path, _line, place}), do: place

    defp candidates(%{path: path, line: line, app: app, key: key, value: value}, tables) do
      place = {app, key}

      whole =
        if Map.has_key?(tables.shipped, place) or Map.has_key?(tables.code, place) or
             Map.has_key?(tables.suite, place),
           do: [{path, line, place}],
           else: []

      options =
        if Keyword.keyword?(value) do
          for {option, _held} <- Enum.reverse(value),
              Map.has_key?(tables.code, {app, key, option}) or
                suite_option?(tables, place, option),
              do: {path, line, {app, key, option}}
        else
          []
        end

      whole ++ options
    end

    defp suite_option?(tables, place, option) do
      case tables.suite do
        %{^place => row} -> Keyword.keyword?(row) and Keyword.has_key?(row, option)
        _none -> false
      end
    end

    defp answers(loaded, {app, key} = place, removed, tables) do
      Map.new(loaded, fn {env, rows} ->
        held =
          rows
          |> Enum.filter(&(&1.app == app and &1.key == key and active?(&1, env)))
          |> Enum.flat_map(&left_of(&1, removed))
          |> Enum.reduce(:unset, &merged(&2, &1))

        {env, normal(answer(held, env, place, tables), key)}
      end)
    end

    defp left_of(%{path: path, line: line, app: app, key: key, value: value}, removed) do
      cond do
        MapSet.member?(removed, {path, line, {app, key}}) ->
          []

        Keyword.keyword?(value) and value != [] ->
          case Enum.reject(value, fn {option, _held} ->
                 MapSet.member?(removed, {path, line, {app, key, option}})
               end) do
            [] -> []
            left -> [left]
          end

        true ->
          [value]
      end
    end

    defp merged(:unset, value), do: value

    defp merged(earlier, later) do
      [app: [key: value]] = Config.Reader.merge([app: [key: earlier]], app: [key: later])
      value
    end

    defp answer(held, env, place, tables) do
      shipped = Map.fetch(tables.shipped, place)
      value = if held == :unset and shipped != :error, do: elem(shipped, 1), else: held

      value =
        if env == :test,
          do: under_suite(value, shipped, Map.fetch(tables.suite, place)),
          else: value

      with_code(value, place, tables.code)
    end

    defp under_suite(value, _shipped, :error), do: value

    defp under_suite(value, shipped, {:ok, row}) do
      cond do
        value == :unset or {:ok, value} == shipped -> row
        Keyword.keyword?(row) and Keyword.keyword?(value) -> Keyword.merge(row, value)
        true -> value
      end
    end

    defp with_code(value, {app, key} = place, code) do
      options = for {{^app, ^key, option}, default} <- code, do: {option, default}

      value = if value == :unset, do: Map.get(code, place, :unset), else: value

      cond do
        options == [] -> value
        value == :unset -> options
        Keyword.keyword?(value) -> Keyword.merge(options, value)
        true -> value
      end
    end

    defp normal(value, :ash_domains) when is_list(value), do: Enum.sort(value)

    defp normal(value, _key) do
      if Keyword.keyword?(value), do: Enum.sort(value), else: value
    end

    @doc "Removes each row or option `drop?` answers true for, given its line, place and node."
    @spec remove(Igniter.t(), Path.t(), (pos_integer(), place(), Macro.t() -> boolean())) ::
            Igniter.t()
    def remove(igniter, path, drop?) do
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
        case prune_value(app_name, key_name, value, &drop?.(meta[:line], &1, &2)) do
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
                case prune_value(app_name, key_name, value, &drop?.(meta[:line], &1, &2)) do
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

    defp empty, do: {:__block__, [lagrange_pruned: true], []}

    defp sweep({:__block__, meta, statements}) when is_list(statements) do
      case Enum.reject(statements, &pruned?/1) do
        [] when statements != [] -> empty()
        kept -> {:__block__, meta, kept}
      end
    end

    defp sweep({:if, _, [_condition, [{_do, body}]]} = node),
      do: if(pruned?(body), do: empty(), else: node)

    defp sweep({:if, _, [_condition, [{_do, body}, {_else, other}]]} = node),
      do: if(pruned?(body) and pruned?(other), do: empty(), else: node)

    defp sweep(node), do: node

    defp pruned?({:__block__, meta, []}), do: meta[:lagrange_pruned] == true
    defp pruned?(_node), do: false

    @doc "The value of a node holding only literals."
    @spec literal(Macro.t()) :: {:ok, term()} | :error
    def literal({:__block__, _, [value]}), do: literal(value)
    def literal({:__aliases__, _, parts}), do: alias_literal(parts)
    def literal({left, right}), do: literal_list([left, right], &List.to_tuple/1)
    def literal({:{}, _, items}), do: literal_list(items, &List.to_tuple/1)
    def literal({:%{}, _, pairs}), do: literal_list(pairs, &Map.new/1)
    def literal({_form, _meta, _args}), do: :error
    def literal(list) when is_list(list), do: literal_list(list, & &1)
    def literal(value), do: {:ok, value}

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

    @doc "The pairs of a keyword node with literal atom keys, or an empty list."
    @spec pairs(Macro.t()) :: [{Macro.t(), Macro.t()}]
    def pairs({:__block__, _, [list]}), do: pairs(list)

    def pairs([_ | _] = list) do
      if Enum.all?(list, &match?({{:__block__, _, [key]}, _} when is_atom(key), &1)),
        do: list,
        else: []
    end

    def pairs(_value), do: []

    defp splice(file, files, env, seen) do
      if MapSet.member?(seen, file) do
        {[], seen}
      else
        files
        |> Map.get(file, [])
        |> Enum.reduce({[], MapSet.put(seen, file)}, fn
          %{app: _} = row, {rows, seen} ->
            {rows ++ [row], seen}

          {:import, target, gate}, {rows, seen} ->
            target = if target == :env, do: "#{env}.exs", else: target

            if gate_allows?(gate, env) do
              {spliced, seen} = splice(target, files, env, seen)
              {rows ++ spliced, seen}
            else
              {rows, seen}
            end

          _opaque, acc ->
            acc
        end)
      end
    end

    defp gate_allows?(gate, env) do
      Enum.all?(gate, fn
        {:in, envs} -> env in envs
        {:not_in, envs} -> env not in envs
        :maybe -> true
      end)
    end

    defp read_node({:__block__, _, statements}, gate, path, repo),
      do: Enum.flat_map(statements, &read_node(&1, gate, path, repo))

    defp read_node({:config, meta, [app, key, value]}, gate, path, repo) do
      with {:ok, app} when is_atom(app) <- literal(app),
           {:ok, key} <- literal(key) do
        [row(path, meta[:line], gate, app, key, value, repo)]
      else
        _not_literal -> [:opaque]
      end
    end

    defp read_node({:config, meta, [app, held]}, gate, path, repo) do
      with {:ok, app} when is_atom(app) <- literal(app),
           [_ | _] = pairs <- pairs(held) do
        for {key, value} <- pairs do
          {:ok, key} = literal(key)
          row(path, meta[:line], gate, app, key, value, repo)
        end
      else
        [] -> if literal(held) == {:ok, []}, do: [], else: [:opaque]
        _not_literal -> [:opaque]
      end
    end

    defp read_node({:import_config, _, [target]}, gate, _path, _repo),
      do: [{:import, import_target(target), gate}]

    defp read_node({:if, _, [condition, clauses]}, gate, path, repo) do
      case condition_gate(condition) do
        {:ok, taken, otherwise} ->
          Enum.flat_map(clauses, fn
            {{:__block__, _, [:do]}, body} -> read_node(body, [taken | gate], path, repo)
            {{:__block__, _, [:else]}, body} -> read_node(body, [otherwise | gate], path, repo)
          end)

        :error ->
          Enum.flat_map(clauses, fn {_clause, body} ->
            read_node(body, [:maybe | gate], path, repo)
          end)
      end
    end

    defp read_node(node, gate, path, repo) do
      if runtime_table?(node) do
        []
      else
        for {name, _, args} = call <- Macro.prewalker(node),
            is_list(args),
            (name == :config and length(args) in [2, 3]) or
              (name == :import_config and length(args) == 1),
            item <- read_node(call, [:maybe | gate], path, repo),
            do: unknown_import(item)
      end
    end

    defp unknown_import({:import, _target, gate}), do: {:import, :unknown, gate}
    defp unknown_import(item), do: item

    defp runtime_table?(node) do
      Enum.any?(Macro.prewalker(node), fn
        {{:., _, [{:__aliases__, _, [:Lagrange, :Product, :Runtime]}, :config]}, _, _} -> true
        _other -> false
      end)
    end

    defp import_target(
           {:<<>>, _, [{:"::", _, [{{:., _, [Kernel, :to_string]}, _, [env]}, _]}, ".exs"]}
         ) do
      if env_call?(env), do: :env, else: :unknown
    end

    defp import_target(node) do
      case literal(node) do
        {:ok, target} when is_binary(target) -> target
        _not_literal -> :unknown
      end
    end

    defp condition_gate({operator, _, [left, right]})
         when operator in [:==, :!=, :in, :"not in"] do
      with true <- env_call?(left),
           {:ok, value} <- literal(right) do
        envs = List.wrap(value)

        if operator in [:==, :in],
          do: {:ok, {:in, envs}, {:not_in, envs}},
          else: {:ok, {:not_in, envs}, {:in, envs}}
      else
        _other -> :error
      end
    end

    defp condition_gate({:not, _, [{:in, meta, args}]}),
      do: condition_gate({:"not in", meta, args})

    defp condition_gate(_condition), do: :error

    defp env_call?({:config_env, _, []}), do: true
    defp env_call?({{:., _, [{:__aliases__, _, [:Mix]}, :env]}, _, []}), do: true
    defp env_call?(_node), do: false

    defp row(path, line, gate, app, key, node, repo) do
      %{
        path: path,
        line: line,
        gate: gate,
        app: app,
        key: key,
        node: node,
        value: term(node, {path, line}, key == repo and not is_nil(repo))
      }
    end

    defp term(node, where, connection?) do
      case {literal(node), pairs(node)} do
        {{:ok, value}, _pairs} ->
          value

        {:error, [_ | _] = pairs} ->
          for {key, value} <- pairs do
            {:ok, option} = literal(key)
            {option, option_term(value, option, where, connection?)}
          end

        {:error, []} ->
          {@opaque_value, where}
      end
    end

    defp option_term(node, option, where, true) when option in @connection do
      case evaluate(node) do
        {:ok, value} -> value
        :error -> {@opaque_value, where, option}
      end
    end

    defp option_term(node, option, where, _connection?) do
      case literal(node) do
        {:ok, value} -> value
        :error -> {@opaque_value, where, option}
      end
    end

    # A repo row's value with the variables a suite reads unset, as a suite's own default answers.
    defp evaluate({{:., _, [{:__aliases__, _, [:System]}, :get_env]}, _, [name | default]}) do
      with {:ok, name} when name in @connection_variables <- literal(name) do
        case default do
          [] -> {:ok, nil}
          [default] -> evaluate(default)
        end
      else
        _other -> :error
      end
    end

    defp evaluate({{:., _, [{:__aliases__, _, [:String]}, :to_integer]}, _, [value]}) do
      with {:ok, text} when is_binary(text) <- evaluate(value),
           {number, ""} <- Integer.parse(text) do
        {:ok, number}
      else
        _other -> :error
      end
    end

    defp evaluate({:||, _, [left, right]}) do
      case evaluate(left) do
        {:ok, falsy} when falsy in [nil, false] -> evaluate(right)
        answered -> answered
      end
    end

    defp evaluate({:<<>>, _, parts}) do
      parts
      |> Enum.map(fn
        text when is_binary(text) -> {:ok, text}
        {:"::", _, [{{:., _, [Kernel, :to_string]}, _, [value]}, _binary]} -> interpolated(value)
        _other -> :error
      end)
      |> then(fn results ->
        if :error in results,
          do: :error,
          else: {:ok, Enum.map_join(results, &elem(&1, 1))}
      end)
    end

    defp evaluate(node), do: literal(node)

    defp interpolated(value) do
      with {:ok, answer} <- evaluate(value), do: {:ok, to_string(answer)}
    end
  end
end
