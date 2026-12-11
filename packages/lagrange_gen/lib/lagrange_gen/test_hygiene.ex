defmodule LagrangeGen.TestHygiene do
  @moduledoc """
  The patterns a test uses in place of a test-kit helper, one row per rule,
  each naming the kit entry to use instead and a `hint` (`testing/FR-053`,
  `testing/FR-054`, `testing/FR-055`). The platform's `source_rules` gate, its
  answer to the Coder's test run and `mix lagrange_gen.check_tests` read them.

  A row's `match` is `{:call, mfas}`, `{:call, mfas, unless_arg: text}` or
  `{:call, mfas, with_arg: {key, value}}` (an AST call, so prose does not
  count; `with_arg` keeps calls given that keyword argument), `{:regex, sources}`,
  `{:regex, sources, except: source_or_list}`, `{:host, []}` (a public URL host outside a
  module, `describe` or test tagged `:integration_reference`), `{:sync, []}` (a kit
  case's `async: false` with no `reason:`, `testing/FR-1098`) or `{:setup, []}` (a
  `setup` that ignores its context and calls a `tests: [fixture_builders:]`
  builder, `testing/FR-1100`). `trees` is `:tests` or `{:clock, globs}`, each
  glob relative to a project. A row with `kit: false` names a remedy outside
  the test kit, so the kit surface check skips it. Plain Elixir, no dependency.
  """
  @moduledoc tier: :public

  @poll ~S/\bEventually\.\w+[!?]?\(|(?<![.\w:])(?:holds\?|value!|eventually|wait_until)\(/
  @poll_definition ~S/\bdefp?\s+(?:holds\?|value!|eventually|wait_until)\(/
  @deadline ~S/System\.monotonic_time\([^)]*\)\s*[-+<>]|[-<>]\s*System\.monotonic_time\(/
  @clock_trees ["lib/lagrange/engine/**/*.ex", "lib/lagrange/build/**/*.ex"]
  @git_init [
    ~S/\[\s*"init"\s*(?:\]|,\s*(?:"-|[a-z_]\w*\s*[\],)]))/,
    ~S/~w[(\[]init(?:\s+-[^\s)\]]*)*\s*[)\]]/,
    ~S/\bgit init\b/
  ]
  @git_init_branch ~S/(?m)^.*(?:"-b"|[\s(]-b[\s)\]]|--initial-branch).*$/
  # A bare init with only flags after it re-initialises whatever repository the caller's
  # GIT_DIR names and sets its core.bare (`testing/FR-9161`).
  @git_init_bare_pathless [
    ~S/\[\s*"init"(?=[^\]]*"--bare")(?:\s*,\s*(?:"-b"\s*,\s*"[^"]*"|"-[^"]*"))*\s*\]/,
    ~S/~w[(\[]init(?=[^)\]]*--bare)(?:\s+(?:-b\s+[^\s)\]]+|-[^\s)\]]*))*\s*[)\]]/,
    ~S{(?m)\bgit init(?=[^\n]*--bare)(?:[ \t]+(?:-b[ \t]+[\w./-]+|-[\w=-]+))*(?:[ \t]*(?:$|[;&|)])|["'`])}
  ]
  @bare_count [
    ~S/\b\w*[Rr]epo\.aggregate\(\s*[A-Z][\w.]*\s*,/,
    ~S/\bAsh\.count!?\(\s*[A-Z][\w.]*\s*[,)]/,
    ~S/(?i)count\(\*\)(?![^"]*\bwhere\b)/
  ]
  @scoped_count [
    ~S/\b\w*[Rr]epo\.aggregate\((?:(?!Ash\.count|[Rr]epo\.aggregate|\n\s*\n)[\s\S]){0,400}?(?:tenant:|scope:|actor:|written_here)/,
    ~S/\bAsh\.count!?\((?:(?!Ash\.count|[Rr]epo\.aggregate|\n\s*\n)[\s\S]){0,400}?(?:tenant:|scope:|actor:|written_here)/
  ]

  @rules [
    %{
      name: :sleep,
      match: {:regex, [~S/(?:\bProcess\.sleep|:timer\.sleep)\b/]},
      trees: :tests,
      instead: "LagrangeTestKit.Events.assert_event/2",
      hint:
        "on the event the wait is for, or assert_receive; for a state with no event, LagrangeTestKit.Within.until/2",
      anchor: "wait-on-events",
      since: "make-the-framework-tests-open-source-ready"
    },
    %{
      name: :polls,
      match: {:regex, [@poll, @deadline], except: @poll_definition},
      trees: :tests,
      instead: "LagrangeTestKit.Events.assert_event/2",
      hint: "or refute_event/2, on the event the code emits",
      anchor: "wait-on-events",
      since: "wait-on-events-and-loopback-hosts"
    },
    %{
      name: :put_env,
      match:
        {:call,
         [{Application, :put_env}, {Application, :put_all_env}, {Application, :delete_env}]},
      trees: :tests,
      instead: "LagrangeTestKit.Config.with_config/2",
      hint:
        "or a `config:` tag; for a process the application started, `LagrangeTestKit.Owner.allow/2` first",
      anchor: "explicit-collaborators",
      since: "derive-races-and-declare-test-state"
    },
    %{
      name: :os_env,
      match: {:call, [{System, :put_env}, {System, :delete_env}]},
      trees: :tests,
      instead: "LagrangeTestKit.Env.with_env/1",
      hint: "or an `env:` tag, passed to a child process as `env:`",
      anchor: "explicit-environment",
      since: "inject-credentials-not-os-env"
    },
    %{
      name: :process_internals,
      match: {:call, [{:sys, :get_state}, {:sys, :replace_state}, {:erlang, :trace}, {:dbg, :_}]},
      trees: :tests,
      instead: "LagrangeTestKit.Events.assert_event/2",
      hint: "on a telemetry event, or assert a public message or a render/1",
      anchor: "process-internals",
      since: "hold-every-test-tree-to-one-hygiene-rule-set"
    },
    %{
      name: :wall_clock,
      match:
        {:call,
         [
           {DateTime, :utc_now},
           {NaiveDateTime, :utc_now},
           {System, :os_time},
           {System, :system_time},
           {:os, :system_time}
         ]},
      trees: {:clock, @clock_trees},
      instead: "LagrangeTestKit.Clock.freeze/1",
      hint: "in the test, and read Engine.Clock.now/0 (Engine.now/0 outside the engine)",
      anchor: "a-clock-you-move",
      since: "settle-engine-runs-on-a-fake-clock"
    },
    %{
      name: :internet_host,
      match: {:host, []},
      trees: :tests,
      instead: "LagrangeTestKit.Ports.stub_port/2",
      hint: "or a loopback listener on 127.0.0.1, or a stub transport (Req.Test)",
      anchor: "hermetic",
      since: "hold-every-test-tree-to-one-hygiene-rule-set"
    },
    %{
      name: :support_require,
      match: {:call, [{Code, :require_file}], unless_arg: "fixture"},
      trees: :tests,
      instead: "use LagrangeTestKit.DataCase",
      hint: "or a support module compiled through elixirc_paths(:test)",
      anchor: "compiled-support",
      since: "hold-every-test-tree-to-one-hygiene-rule-set"
    },
    %{
      name: :oban_testing_use,
      match: {:regex, [~S/(?m)^[ \t]*use Oban\.Testing,\s*repo: [A-Z]\w*\.Repo\b/]},
      trees: :tests,
      instead: "use LagrangeTestKit.DataCase",
      hint: "through the product's case template, which declares it",
      anchor: "owner-per-test",
      since: "declare-test-setup-once"
    },
    %{
      name: :sandbox,
      match:
        {:call,
         for(
           fun <- [:mode, :checkout, :checkin, :allow, :unboxed_run],
           do: {Ecto.Adapters.SQL.Sandbox, fun}
         )},
      trees: :tests,
      instead: "LagrangeTestKit's `sandbox:` option",
      hint: "through the product's case template; the test kit owns checkout and mode",
      anchor: "owner-per-test",
      since: "cut-coder-rework"
    },
    %{
      name: :tmp_dir,
      match: {:call, [{System, :tmp_dir!}, {System, :tmp_dir}]},
      trees: :tests,
      instead: "@tag tmp_dir: Gatehouse.Tests.TmpDir.run()",
      hint: "and read the tmp_dir key of the test context; ExUnit makes one per test",
      anchor: "lifecycle-in-the-test",
      since: "consolidate-test-boilerplate"
    },
    %{
      name: :link,
      match: {:call, [{File, :ln_s}, {File, :ln_s!}]},
      trees: :tests,
      instead: "a tree under `System.tmp_dir!/0` that `on_exit` removes",
      hint:
        "listed in the link and tmp_dir seams; a link left in a `tmp_dir` loops every walk that follows it",
      anchor: "lifecycle-in-the-test",
      since: "bound-the-gate-and-test-load",
      kit: false
    },
    %{
      name: :git_init_branch,
      match: {:regex, @git_init, except: @git_init_branch},
      trees: :tests,
      instead: "git init -b main",
      hint: "or `--initial-branch=main`; a host's `init.defaultBranch` must not pick the branch",
      anchor: "hermetic",
      since: "keep-the-hosts-git-config-out-of-tests",
      kit: false
    },
    %{
      name: :git_init_bare_pathless,
      match: {:regex, @git_init_bare_pathless},
      trees: :tests,
      instead: "git init --bare -b main PATH",
      hint:
        "name the repository's path; with only flags, an inherited GIT_DIR's repository is re-initialised and made bare",
      anchor: "hermetic",
      since: "keep-the-git-environment-out-of-tests",
      kit: false
    },
    %{
      name: :sync_no_reason,
      match: {:sync, []},
      trees: :tests,
      instead: ~s(`async: false, reason: "..."`),
      hint: "naming what the module shares, or no `async:` so the module runs async",
      anchor: "owner-per-test",
      since: "make-tests-fast-by-construction"
    },
    %{
      name: :unscoped_count,
      match: {:regex, @bare_count, except: @scoped_count},
      trees: :tests,
      instead: "LagrangeTestKit.Queries.own_count/3",
      hint:
        "or pass `tenant:`, `scope:` or `actor:`; another test's committed rows are never counted",
      anchor: "owner-per-test",
      since: "prevent-flaky-tests-at-the-platform"
    },
    %{
      name: :setup_rebuilds,
      match: {:setup, []},
      trees: :tests,
      instead: "LagrangeTestKit.Fixtures.once/2",
      hint: "in `setup_all`, so the module builds the fixture once and its tests read it",
      anchor: "lifecycle-in-the-test",
      since: "make-tests-fast-by-construction"
    }
  ]

  @example_domains ~w(example.com example.org example.net)
  @reserved_tlds ~w(test example invalid localhost)
  @namespace_hosts ~w(www.w3.org)
  @documentation_nets ["192.0.2.", "198.51.100.", "203.0.113.", "127.", "0.0.0.0"]
  @docs [:moduledoc, :doc, :typedoc, :shortdoc]
  @url ~r{\b(?:https?|wss?)://(?:[^@/\s"'#]+@)?(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9.\-]+)}

  @type row :: %{
          optional(:kit) => false,
          name: atom(),
          match: tuple(),
          trees: :tests | {:clock, [String.t()]},
          instead: String.t(),
          hint: String.t(),
          anchor: String.t(),
          since: String.t()
        }
  @type finding :: %{
          line: pos_integer(),
          rule: atom(),
          instead: String.t(),
          hint: String.t(),
          anchor: String.t()
        }

  @doc "Every row, in the order the practices doc lists them."
  @spec rules() :: [row()]
  def rules, do: @rules

  @doc "The names of the rows that read test trees."
  @spec test_rows() :: [atom()]
  def test_rows, do: for(%{trees: :tests, name: name} <- @rules, do: name)

  @doc """
  The hits of the rows named in `names` in `source`, one per rule and line,
  by line. `builders:` replaces `fixture_builders/1` of the current project.
  """
  @spec findings(String.t(), [atom()], keyword()) :: [finding()]
  def findings(source, names \\ test_rows(), opts \\ []) do
    rows = Enum.filter(@rules, &(&1.name in names))
    kinds = Enum.map(rows, &elem(normal(&1.match), 0))
    ast = if Enum.any?(kinds, &(&1 in [:call, :sync, :setup])), do: quoted(source)

    builders =
      if :setup in kinds, do: Keyword.get_lazy(opts, :builders, fn -> fixture_builders() end)

    rows
    |> Enum.flat_map(fn row ->
      for line <- row.match |> normal(builders) |> lines(source, ast) |> Enum.uniq(),
          do: %{
            line: line,
            rule: row.name,
            instead: row.instead,
            hint: row.hint,
            anchor: row.anchor
          }
    end)
    |> Enum.sort_by(&{&1.line, &1.rule})
  end

  @doc """
  The findings on the added lines of `added`, `%{path => MapSet | :all}` with
  paths relative to `dir`, each also naming its `file`.
  """
  @spec findings_in(Path.t(), %{String.t() => MapSet.t() | :all}, [atom()]) :: [map()]
  def findings_in(dir, added, names \\ test_rows()) do
    for {file, lines} <- Enum.sort(added),
        Path.extname(file) in [".ex", ".exs"],
        {:ok, source} <- [File.read(Path.join(dir, file))],
        finding <- findings(source, names),
        lines == :all or MapSet.member?(lines, finding.line),
        do: Map.put(finding, :file, file)
  end

  @doc "The lines each file gains in a `git diff --unified=0`, as `%{path => MapSet}`."
  @spec added_lines(String.t()) :: %{String.t() => MapSet.t()}
  def added_lines(diff) do
    diff
    |> String.split("\n")
    |> Enum.reduce({%{}, nil}, fn line, {acc, file} ->
      case {line, Regex.run(~r/^@@ -\S+ \+(\d+)(?:,(\d+))? @@/, line)} do
        {"+++ b/" <> path, _} ->
          {Map.put_new(acc, path, MapSet.new()), path}

        {_, [_, start | count]} when file != nil ->
          start = String.to_integer(start)
          count = String.to_integer(List.first(count, "1"))
          lines = MapSet.new(start..(start + count - 1)//1)
          {Map.update!(acc, file, &MapSet.union(&1, lines)), file}

        _ ->
          {acc, file}
      end
    end)
    |> elem(0)
  end

  @doc "Whether `host` is loopback, reserved for documentation or tests, or has no dot."
  @spec reserved_host?(String.t()) :: boolean()
  def reserved_host?("[" <> _ = host),
    do: host == "[::1]" or String.starts_with?(host, "[2001:db8")

  def reserved_host?(host) do
    host = String.downcase(String.trim_trailing(host, "."))
    tld = host |> String.split(".") |> List.last()

    tld in @reserved_tlds or host in @example_domains or host in @namespace_hosts or
      Enum.any?(@example_domains, &String.ends_with?(host, "." <> &1)) or
      Enum.any?(@documentation_nets, &String.starts_with?(host, &1)) or
      not String.contains?(host, ".")
  end

  @doc """
  The builders `tests: [fixture_builders:]` names in the `.gatehouse.exs`
  of `root`, `[{module, function}]`; with no `root`, of the project the
  current directory is in. Empty when there is no such file or key.
  """
  @spec fixture_builders(Path.t() | nil) :: [{module(), atom()}]
  def fixture_builders(root \\ nil) do
    case if(root, do: Path.join(root, ".gatehouse.exs"), else: project_config(File.cwd!())) do
      nil -> []
      config -> cached_builders(config)
    end
  end

  @doc """
  What a cached scan of these rows also depends on besides their code: the
  builders of `fixture_builders/1`, so a changed list rescans every file.
  """
  @spec cache_key() :: term()
  def cache_key, do: fixture_builders()

  defp project_config(dir) do
    config = Path.join(dir, ".gatehouse.exs")
    parent = Path.dirname(dir)

    cond do
      File.regular?(config) -> config
      parent == dir -> nil
      true -> project_config(parent)
    end
  end

  defp cached_builders(config) do
    case File.stat(config, time: :posix) do
      {:ok, %{mtime: mtime}} ->
        key = {__MODULE__, :builders, config}

        case :persistent_term.get(key, nil) do
          {^mtime, builders} ->
            builders

          _stale ->
            builders = read_builders(config)
            :persistent_term.put(key, {mtime, builders})
            builders
        end

      {:error, _} ->
        []
    end
  end

  defp read_builders(config) do
    with {settings, _binding} when is_list(settings) <- Code.eval_file(config),
         tests when is_list(tests) <- settings[:tests],
         builders when is_list(builders) <- tests[:fixture_builders] do
      for {module, fun} <- builders, is_atom(module) and is_atom(fun), do: {module, fun}
    else
      _ -> []
    end
  end

  defp normal({:setup, opts}, builders),
    do: {:setup, Keyword.put(opts, :builders, builders || [])}

  defp normal(match, _builders), do: normal(match)

  defp normal({:call, mfas}), do: {:call, mfas, []}
  defp normal({:regex, sources}), do: {:regex, sources, []}
  defp normal(match), do: match

  defp quoted(source) do
    case Code.string_to_quoted(source, columns: false) do
      {:ok, ast} -> ast
      {:error, _} -> nil
    end
  end

  defp lines({:call, _mfas, _opts}, _source, nil), do: []

  defp lines({:call, mfas, opts}, _source, ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [module, fun]}, meta, args} = node, acc when is_atom(fun) and is_list(args) ->
          if call?(mfas, module(module), fun) and not excepted?(opts, args),
            do: {node, [meta[:line] || 1 | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp lines({:sync, _opts}, _source, nil), do: []

  defp lines({:sync, _opts}, _source, ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {:use, meta, [case, opts]} = node, acc when is_list(opts) ->
          if module(case) != ExUnit.Case and Keyword.keyword?(opts) and
               Keyword.get(opts, :async) == false and not Keyword.has_key?(opts, :reason),
             do: {node, [meta[:line] || 1 | acc]},
             else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp lines({:setup, _opts}, _source, nil), do: []

  defp lines({:setup, opts}, _source, ast) do
    builders = opts[:builders]

    if builders == [], do: [], else: setup_lines(ast, builders)
  end

  defp lines({:regex, sources, opts}, source, _ast) do
    except =
      case opts[:except] do
        nil -> MapSet.new()
        except -> MapSet.new(Enum.flat_map(List.wrap(except), &regex_lines(source, &1)))
      end

    sources
    |> Enum.flat_map(&regex_lines(source, &1))
    |> Enum.reject(&MapSet.member?(except, &1))
    |> Enum.sort()
  end

  defp lines({:host, _opts}, source, _ast) do
    if String.contains?(source, "://"), do: host_lines(source), else: []
  end

  defp setup_lines(ast, builders) do
    aliases = aliases(ast)

    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {:setup, _meta, args} = node, acc when is_list(args) ->
          {node, Enum.reverse(rebuilds(args, builders, aliases)) ++ acc}

        node, acc ->
          {node, acc}
      end)

    found |> Enum.reverse() |> Enum.sort()
  end

  defp rebuilds([[do: body]], builders, aliases), do: builder_calls(body, builders, aliases)

  defp rebuilds([context, [do: body]], builders, aliases) do
    if MapSet.disjoint?(vars(context), vars(body)),
      do: builder_calls(body, builders, aliases),
      else: []
  end

  defp rebuilds(_args, _builders, _aliases), do: []

  defp builder_calls(body, builders, aliases) do
    {_ast, found} =
      Macro.prewalk(body, [], fn
        {{:., _, [module, fun]}, meta, args} = node, acc when is_atom(fun) and is_list(args) ->
          if {expand(module, aliases), fun} in builders,
            do: {node, [meta[:line] || 1 | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp vars(ast) do
    {_ast, found} =
      Macro.prewalk(ast, MapSet.new(), fn
        {name, _meta, context} = node, acc when is_atom(name) and is_atom(context) ->
          if String.starts_with?(Atom.to_string(name), "_"),
            do: {node, acc},
            else: {node, MapSet.put(acc, name)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp aliases(ast) do
    {_ast, found} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{:__aliases__, _, parts}]} = node, acc ->
          {node, Map.put(acc, List.last(parts), parts)}

        {:alias, _, [{:__aliases__, _, parts}, [as: {:__aliases__, _, [as]}]]} = node, acc ->
          {node, Map.put(acc, as, parts)}

        {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, subs}]} = node, acc ->
          {node,
           Enum.reduce(subs, acc, fn
             {:__aliases__, _, parts}, acc -> Map.put(acc, List.last(parts), base ++ parts)
             _other, acc -> acc
           end)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp expand({:__aliases__, _, [first | rest] = parts}, aliases) when is_atom(first) do
    if Enum.all?(parts, &is_atom/1),
      do: Module.concat(Map.get(aliases, first, [first]) ++ rest)
  end

  defp expand(module, _aliases), do: module(module)

  defp regex_lines(source, regex) do
    for [{at, _}] <- Regex.scan(Regex.compile!(regex), source, return: :index, capture: :first),
        do: line_at(source, at)
  end

  defp line_at(source, at), do: length(String.split(binary_part(source, 0, at), "\n"))

  defp module({:__aliases__, _, parts}) do
    if Enum.all?(parts, &is_atom/1), do: Module.concat(parts)
  end

  defp module(module) when is_atom(module), do: module
  defp module(_other), do: nil

  defp call?(_mfas, nil, _fun), do: false
  defp call?(mfas, module, fun), do: Enum.any?(mfas, &(&1 == {module, fun} or &1 == {module, :_}))

  defp excepted?(opts, args) do
    case {opts[:unless_arg], opts[:with_arg], args} do
      {text, _, [first | _]} when is_binary(text) ->
        String.contains?(Macro.to_string(first), text)

      {_, {key, value}, _} ->
        not Enum.any?(args, &(is_list(&1) and {key, value} in &1))

      _ ->
        false
    end
  end

  defp host_lines(source) do
    with {:ok, tags} <- Code.string_to_quoted(source, columns: false, token_metadata: true),
         {:ok, ast} <-
           Code.string_to_quoted(source,
             columns: false,
             literal_encoder: &{:ok, {:__block__, &2, [&1]}}
           ) do
      exempt = exempt(tags)

      {_ast, found} =
        Macro.prewalk(ast, [], fn
          {:@, _, [{doc, _, _}]}, acc when doc in @docs ->
            {:ok, acc}

          {:__block__, meta, [text]} = node, acc when is_binary(text) ->
            {node, urls(text, meta) ++ acc}

          {:<<>>, meta, parts} = node, acc ->
            {node, Enum.flat_map(parts, &urls(&1, meta)) ++ acc}

          node, acc ->
            {node, acc}
        end)

      found |> Enum.reject(fn line -> Enum.any?(exempt, &in_range?(line, &1)) end) |> Enum.sort()
    else
      _ -> []
    end
  end

  defp urls(text, meta) when is_binary(text) do
    offset = if meta[:delimiter] in [~s("""), "'''"], do: 1, else: 0

    for [{at, _}, {from, size}] <- Regex.scan(@url, text, return: :index),
        not reserved_host?(binary_part(text, from, size)),
        do: (meta[:line] || 1) + offset + line_at(text, at) - 1
  end

  defp urls(_part, _meta), do: []

  defp in_range?(_line, :all), do: true
  defp in_range?(line, {from, to}), do: line >= from and line <= to

  defp exempt(ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {:@, _, [{:moduletag, _, [value]}]} = node, acc ->
          {node, if(reference?(value), do: [:all | acc], else: acc)}

        {:describe, meta, [_name, [{:do, body}]]} = node, acc ->
          {node, if(describetag?(body), do: [range(meta) | acc], else: acc)}

        {:__block__, _, exprs} = node, acc ->
          {node, tagged_tests(exprs) ++ acc}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp describetag?({:__block__, _, exprs}), do: Enum.any?(exprs, &describetag?/1)
  defp describetag?({:@, _, [{:describetag, _, [value]}]}), do: reference?(value)
  defp describetag?(_expr), do: false

  defp tagged_tests(exprs) do
    exprs
    |> Enum.reduce({false, []}, fn
      {:@, _, [{:tag, _, [value]}]}, {tagged, acc} ->
        {tagged or reference?(value), acc}

      {:test, meta, _args}, {true, acc} ->
        {false, [range(meta) | acc]}

      {:test, _meta, _args}, {false, acc} ->
        {false, acc}

      _expr, state ->
        state
    end)
    |> elem(1)
  end

  defp range(meta), do: {meta[:line] || 1, get_in(meta, [:end, :line]) || meta[:line] || 1}

  defp reference?(:integration_reference), do: true

  defp reference?(values) when is_list(values),
    do: Enum.any?(values, &(&1 in [:integration_reference, {:integration_reference, true}]))

  defp reference?(_value), do: false
end
