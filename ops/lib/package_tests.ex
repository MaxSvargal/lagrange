if !Code.ensure_loaded?(Ops.SourceCache), do: Code.require_file("source_cache.ex", __DIR__)

if !Code.ensure_loaded?(AxonnGen.TestHygiene),
  do: Code.require_file("../../sdk/axonn_gen/lib/axonn_gen/test_hygiene.ex", __DIR__)

for {module, file} <- [
      {Ops.ContextExports, "context_exports.ex"},
      {Ops.FrameworkVocabulary, "framework_vocabulary.ex"}
    ],
    !Code.ensure_loaded?(module) do
  Code.require_file(file, __DIR__)
end

defmodule Ops.PackageTests do
  @moduledoc """
  Static checks over a test tree: what a framework package's tests may name,
  how large and how deterministic they are (`testing/FR-006` to `FR-010`).
  The product checks (`Ops.ProductTests`) call `:overlap` and `:sync` over
  app trees as they are; `:sleep` reads `AxonnGen.TestHygiene`'s row, which
  `source_rules` enforces (`testing/FR-053`).

  A tree is `dir/test`; `dir` holds `test.ceiling` (`lines N`, `sync N`).
  Nothing is compiled: readers load this file with `Code.require_file/2`.
  """

  @packages [
    "packages/axonn_resource",
    "packages/axonn_engine",
    "packages/axonn_platform",
    "packages/axonn_model_access"
  ]
  @checks [:app_refs, :vocabulary, :overlap, :sync, :private]
  @source_exts ~w(.ex .exs)
  @app_ref ~r/\b(AxonnWeb|AxonnAdminWeb|Axonn\.DataCase|Axonn\.TestSupport|Axonn\.ConnCase)\b|(?<![\w])\.env(?![\w(])/
  @sync_use ~r/^\s*use\s+[\w.]+.*\basync:\s*false/
  @sync_reason ~r/^\s*#\s*Sync:\s*\S/
  @credentials [
    ~r/sk-ant-[A-Za-z0-9_\-]{8,}/,
    ~r/sk-[A-Za-z0-9]{32,}/,
    ~r/gh[pousr]_[A-Za-z0-9]{20,}/,
    ~r/AKIA[0-9A-Z]{16}/,
    ~r/xox[abpr]-[A-Za-z0-9\-]{10,}/,
    ~r/-----BEGIN [A-Z ]*PRIVATE KEY-----/,
    ~r/(?i)bearer\s+[A-Za-z0-9_\-\.=]{20,}/
  ]

  @type finding :: %{
          required(:file) => String.t() | nil,
          required(:line) => pos_integer() | nil,
          required(:detail) => String.t(),
          optional(:report) => true
        }

  @doc "`{hard, reported}`: the findings that fail a gate and the ceiling findings that do not (`testing/FR-059`)."
  @spec split([finding()]) :: {[finding()], [finding()]}
  def split(findings), do: Enum.split_with(findings, &(!Map.get(&1, :report, false)))

  @doc "The checks `findings/2` runs."
  def checks, do: @checks

  @doc "The framework packages present under `root`, relative to it."
  @spec packages(Path.t()) :: [String.t()]
  def packages(root), do: Enum.filter(@packages, &File.dir?(Path.join(root, &1)))

  @doc "The package or app directory under `root` that holds `path`, or `nil`."
  def owner(path, dirs) do
    Enum.find(dirs, &String.starts_with?(path, &1 <> "/"))
  end

  @doc "Every finding of `check` over `dir/test`, as `%{file, line, detail}` with `file` relative to `dir`."
  @spec findings(Path.t(), atom(), keyword()) :: [finding()]
  def findings(dir, check, opts \\ [])

  def findings(dir, :app_refs, _opts), do: line_scan(dir, sources(dir), &app_ref/1)

  def findings(dir, :sleep, _opts) do
    for file <- sources(dir),
        hit <- AxonnGen.TestHygiene.findings(File.read!(Path.join(dir, file)), [:sleep]),
        do: %{file: file, line: hit.line, detail: "sleeps: use #{hit.instead} #{hit.hint}"}
  end

  def findings(dir, :private, _opts), do: line_scan(dir, text_files(dir), &private/1)

  def findings(dir, :sync, _opts) do
    for file <- sources(dir),
        lines = lines(dir, file),
        {line, n} <- unexplained_sync(lines),
        do: %{file: file, line: n, detail: "async: false with no `# Sync:` reason above: #{line}"}
  end

  def findings(dir, :vocabulary, _opts) do
    ceiling = vocabulary_ceiling(dir)
    declared = declared(dir)

    hits =
      for file <- sources(dir),
          text = without_declared(File.read!(Path.join(dir, file)), declared),
          counts = Ops.FrameworkVocabulary.count(text),
          words = for({word, n} <- Enum.sort(counts), n > 0, do: "#{word} #{n}"),
          words != [],
          do: {file, counts, words}

    total = hits |> Enum.flat_map(fn {_, counts, _} -> Map.values(counts) end) |> Enum.sum()

    if total > ceiling,
      do:
        for(
          {file, _, words} <- hits,
          do: %{file: file, line: nil, report: true, detail: Enum.join(words, ", ")}
        ),
      else: []
  end

  def findings(dir, :overlap, opts) do
    tests = tests(dir)
    baseline = overlap_baseline(dir)

    duplicates =
      for {key, held} <- duplicates(tests), key not in baseline do
        [first | _] = held

        %{
          file: first.file,
          line: first.line,
          report: true,
          detail: "#{key} is held by " <> Enum.map_join(held, ", ", &describe/1)
        }
      end

    duplicates ++ unkeyed_findings(dir, unkeyed(tests), opts)
  end

  defp unkeyed_findings(dir, unkeyed, opts) do
    case Map.fetch(ceilings(dir), "unkeyed") do
      :error ->
        for test <- unkeyed,
            do: %{
              file: test.file,
              line: test.line,
              report: true,
              detail: "unkeyed: " <> describe(test)
            }

      {:ok, ceiling} when length(unkeyed) <= ceiling ->
        []

      {:ok, ceiling} ->
        changed = opts[:changed]
        named = if changed, do: Enum.filter(unkeyed, &(&1.file in changed)), else: unkeyed
        named = if named == [], do: unkeyed, else: named

        for test <- named,
            do: %{
              file: test.file,
              line: test.line,
              report: true,
              detail: "unkeyed #{length(unkeyed)} > #{ceiling}: " <> describe(test)
            }
    end
  end

  defp describe(test), do: "#{test.file}:#{test.line} #{inspect(test.name)}"

  # -- ceilings --------------------------------------------------------------

  @doc "`dir/test.ceiling` as `%{key => n}`; an absent file is an empty map."
  @spec ceilings(Path.t()) :: %{String.t() => non_neg_integer()}
  def ceilings(dir) do
    case File.read(Path.join(dir, "test.ceiling")) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            line = String.trim(line),
            line != "" and not String.starts_with?(line, "#"),
            [key, n | _] = String.split(line),
            into: %{},
            do: {key, String.to_integer(n)}

      {:error, _} ->
        %{}
    end
  end

  @doc "`{:ok | :over, lines, ceiling}` for the tree's test lines against `lines N`."
  @spec ceiling(Path.t()) :: {:ok | :over, non_neg_integer(), non_neg_integer() | nil}
  def ceiling(dir) do
    count = line_count(dir)

    case Map.fetch(ceilings(dir), "lines") do
      {:ok, ceiling} when count <= ceiling -> {:ok, count, ceiling}
      {:ok, ceiling} -> {:over, count, ceiling}
      :error -> {:over, count, nil}
    end
  end

  @doc "The counts `test.ceiling` holds for a package: `lines` and `sync`."
  def counts(dir), do: %{"lines" => line_count(dir), "sync" => sync_count(dir)}

  @doc "The test source lines under `dir/test`."
  def line_count(dir) do
    dir |> sources() |> Enum.map(&line_total(dir, &1)) |> Enum.sum()
  end

  @doc """
  The `*_test.exs` files under `dir/test` whose code `use`s a `…Case` with
  `async: false`; a heredoc or a support script does not count.
  """
  def sync_count(dir) do
    dir
    |> sources()
    |> Enum.filter(&String.ends_with?(&1, "_test.exs"))
    |> Enum.count(&sync_case?(dir |> Path.join(&1) |> File.read!()))
  end

  defp sync_case?(source) do
    case Code.string_to_quoted(source) do
      {:ok, ast} ->
        ast
        |> Macro.prewalk(false, fn node, found -> {node, found or sync_use?(node)} end)
        |> elem(1)

      {:error, _} ->
        source |> String.split("\n") |> Enum.any?(&Regex.match?(@sync_use, &1))
    end
  end

  defp sync_use?({:use, _, [{:__aliases__, _, parts}, opts]}) when is_list(opts),
    do: String.ends_with?(Atom.to_string(List.last(parts)), "Case") and opts[:async] == false

  defp sync_use?(_node), do: false

  @doc """
  Each count of `counts` over its row in `dir/test.ceiling`, as findings
  naming the tree, the count and the ceiling. A missing row is a finding.
  """
  def over(dir, counts) do
    ceilings = ceilings(dir)

    for {key, count} <- Enum.sort(counts),
        ceiling = Map.get(ceilings, key),
        ceiling == nil or count > ceiling,
        do: over_finding(dir, key, count, ceiling)
  end

  defp over_finding(dir, key, count, ceiling) do
    %{
      file: nil,
      line: nil,
      report: true,
      detail:
        "#{Path.basename(dir)}: #{key} #{count} > #{ceiling || "no row"} in #{Path.join(Path.basename(dir), "test.ceiling")}"
    }
  end

  @doc "Every finding for the package at `dir`: each check and its ceiling."
  def report(dir) do
    checks = for check <- @checks, finding <- findings(dir, check), do: {check, finding}
    checks ++ for finding <- over(dir, counts(dir)), do: {:ceiling, finding}
  end

  # -- the repeat check ------------------------------------------------------

  @doc """
  Runs `mix test` in `dir` `runs` times, each with its own random seed, and
  returns each test that failed in some runs and passed in others, with one
  seed that failed it. A run that ran no test is not compared.

  `:files` limits the runs to those files. `:side_by_side` compiles once and
  starts every seed at once, each its own partition, so its own database, and
  its own `TMPDIR` and free endpoint ports, with an even share of the
  schedulers as `--max-cases`, or `:max_cases`, from partition `:first_partition`
  (1 by default). It leaves out `:tmp_dir` tests: ExUnit puts
  their folder at one path under `dir`, which runs side by side would share. `:env` is added to each run's environment, and
  `:progress` receives a line as each seed finishes.
  """
  @spec repeat(Path.t(), pos_integer(), keyword()) :: [%{test: String.t(), seed: integer()}]
  def repeat(dir, runs, opts \\ []), do: dir |> seeded_runs(runs, opts) |> differing()

  @doc """
  The runs behind `repeat/3`: `{seed, failures}` for each run that ran a test,
  a failure being `%{test: name, file: path relative to dir, detail: its first
  lines, pool: the run's pool line or nil}`.
  """
  def seeded_runs(dir, runs, opts \\ []) do
    files = Keyword.get(opts, :files, [])
    env = [{"MIX_ENV", "test"} | Keyword.get(opts, :env, [])]
    seeds = Enum.take(Stream.uniq(Stream.repeatedly(fn -> :rand.uniform(999_999) end)), runs)

    progress = Keyword.get(opts, :progress, fn _ -> :ok end)
    started = System.monotonic_time(:second)

    if opts[:side_by_side] do
      case System.cmd("mix", ["compile"], cd: dir, env: env, stderr_to_stdout: true) do
        {_out, 0} -> :ok
        {out, status} -> Mix.raise("`mix compile` in #{dir} exited #{status}:\n#{out}")
      end

      cases = to_string(opts[:max_cases] || max(div(System.schedulers_online(), runs), 1))
      first = Keyword.get(opts, :first_partition, 1)

      seeds
      |> Enum.with_index(first)
      |> Task.async_stream(
        fn {seed, index} ->
          args = ["--no-compile", "--max-cases", cases, "--exclude", "tmp_dir" | files]
          tmp = Path.join(System.tmp_dir!(), "axonn-seed-#{System.pid()}-#{index}-#{seed}")
          File.mkdir_p!(tmp)

          result =
            run_once(dir, seed, args, [
              {"MIX_TEST_PARTITION", "#{index}"},
              {"TMPDIR", tmp} | free_ports() ++ env
            ])

          File.rm_rf(tmp)
          progress.(seed_done(seed, result, started))
          {seed, result}
        end,
        timeout: :infinity,
        max_concurrency: runs
      )
      |> Enum.flat_map(fn
        {:ok, {seed, {:ok, failed, _pool}}} -> [{seed, failed}]
        _ -> []
      end)
    else
      for seed <- seeds,
          result = run_once(dir, seed, files, env),
          progress.(seed_done(seed, result, started)),
          {:ok, failed, _pool} <- [result],
          do: {seed, failed}
    end
  end

  defp free_ports do
    sockets =
      for name <- ~w(AXONN_WEB_TEST_PORT AXONN_FRAME_TEST_PORT AXONN_GALLERY_TEST_PORT) do
        {:ok, socket} = :gen_tcp.listen(0, [])
        {:ok, port} = :inet.port(socket)
        {name, to_string(port), socket}
      end

    Enum.map(sockets, fn {name, port, socket} ->
      :gen_tcp.close(socket)
      {name, port}
    end)
  end

  defp seed_done(seed, result, started) do
    minutes = Float.round((System.monotonic_time(:second) - started) / 60, 1)

    case result do
      {:ok, failed, pool} ->
        Enum.join(
          ["seed #{seed} done after #{minutes} min, #{length(failed)} failures"] ++
            List.wrap(pool && "  " <> pool) ++
            Enum.map(failed, &"  #{&1.file}: #{&1.test}\n#{&1.detail}"),
          "\n"
        )

      {:error, tail} ->
        "seed #{seed} ran no tests after #{minutes} min; its output ended:\n#{tail}"
    end
  end

  @doc """
  The tests that failed in some of `results` and passed in others, with a
  failing seed and that seed's pool line.
  """
  def differing(results) do
    all_failed = for({_seed, failed} <- results, %{test: test} <- failed, uniq: true, do: test)

    for test <- Enum.sort(all_failed),
        failing =
          for(
            {seed, failed} <- results,
            %{} = failure <- [Enum.find(failed, &(&1.test == test))],
            do: {seed, failure[:pool], failure[:detail]}
          ),
        length(failing) < length(results),
        {seed, pool, detail} = hd(failing),
        do: %{test: test, seed: seed, pool: pool, detail: detail, file: file(results, seed, test)}
  end

  @doc """
  Splits `differing/1` of `results` by rerunning each test's file alone under
  its failing seed (`testing/FR-079`): `seeded` failed alone too, `load` passed
  alone. `:env` as in `seeded_runs/3`.
  """
  @spec settle(Path.t(), [{integer(), [map()]}], keyword()) :: %{seeded: [map()], load: [map()]}
  def settle(dir, results, opts \\ []) do
    env = [{"MIX_ENV", "test"} | Keyword.get(opts, :env, [])]

    {load, seeded} =
      results
      |> differing()
      |> Enum.split_with(fn %{test: test, seed: seed, file: file} ->
        case run_once(dir, seed, [file], env) do
          {:ok, failures, _pool} -> not Enum.any?(failures, &(&1.test == test))
          {:error, _} -> false
        end
      end)

    %{seeded: seeded, load: load}
  end

  @doc "The line printed for a `load` entry of `settle/3`."
  def load_line(%{test: test, seed: seed, detail: detail}) do
    first =
      (detail || "") |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.find("", &(&1 != ""))

    "load-sensitive: #{test} under --seed #{seed}: #{first}"
  end

  defp file(results, seed, test) do
    {_, failures} = List.keyfind(results, seed, 0)
    Enum.find_value(failures, &(&1.test == test && &1[:file]))
  end

  @doc "The `pool <repo>: ...` line a starved run prints (`testing/FR-062`), or nil."
  def pool_line(out) do
    case Regex.run(~r/^pool \S+: \d+ connections .*$/m, out) do
      [line] -> String.trim_trailing(line)
      nil -> nil
    end
  end

  defp detail(block) do
    block
    |> String.split("\n")
    |> Enum.drop(2)
    |> Enum.take_while(&(&1 == "" or String.starts_with?(&1, " ")))
    |> Enum.reject(&(String.trim(&1) == ""))
    |> Enum.take(8)
    |> Enum.map_join("\n", &("    " <> String.trim(&1)))
  end

  defp run_once(dir, seed, args, env) do
    {out, _status} =
      System.cmd("mix", ["test", "--seed", to_string(seed) | args],
        cd: dir,
        env: env,
        stderr_to_stdout: true
      )

    if Regex.match?(~r/\d+ (tests?|propert(y|ies)|doctests?)\b|Result: (\d+\/)?\d+ passed/, out) do
      pool = pool_line(out)

      failures =
        for block <- Regex.split(~r/^(?=\s+\d+\) test )/m, out),
            [_, name, file] <- [Regex.run(~r/\A\s+\d+\) (test .+ \(.+\))\n\s+(\S+?):\d+/, block)],
            do: %{test: name, file: file, detail: detail(block), pool: pool}

      {:ok, failures, pool}
    else
      {:error, out |> String.split("\n") |> Enum.take(-20) |> Enum.join("\n")}
    end
  end

  # -- the overlap scan --------------------------------------------------------

  @doc """
  Every test under `dir/test` with its keys, read from the source: its
  `subject` tag, else its `scenario` tag, merged module < describe < test as
  ExUnit merges them. A test generated by a comprehension counts once; a key
  that is not a literal is held by that test alone; an interpolated key also
  lists its literal leading part in `prefixes`.
  """
  @spec tests(Path.t()) :: [
          %{
            file: String.t(),
            line: integer(),
            name: String.t(),
            keys: [String.t()] | nil,
            prefixes: [String.t()]
          }
        ]
  def tests(dir, opts \\ []) do
    for file <- sources(dir),
        String.ends_with?(file, "_test.exs"),
        test <- read_tests(Path.join(dir, file), file, opts[:cache]),
        do: test
  end

  defp read_tests(path, file, true),
    do: Ops.SourceCache.fetch(__MODULE__, :tests, path, &file_tests(&1, file))

  defp read_tests(path, file, _cache), do: path |> File.read!() |> file_tests(file)

  @doc "Every key held by two tests or more, with those tests."
  def duplicates(tests) do
    tests
    |> Enum.flat_map(fn test -> for key <- test.keys || [], is_binary(key), do: {key, test} end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.filter(fn {_key, held} -> length(held) > 1 end)
    |> Enum.sort()
  end

  @doc "The tests with no key."
  def unkeyed(tests), do: Enum.filter(tests, &(&1.keys == nil))

  defp overlap_baseline(dir) do
    case File.read(Path.join(dir, "overlap.baseline")) do
      {:ok, text} ->
        text |> String.split("\n", trim: true) |> Enum.map(&String.trim/1) |> MapSet.new()

      {:error, _} ->
        MapSet.new()
    end
  end

  defp file_tests(source, file) do
    case Code.string_to_quoted(source, columns: false, file: file) do
      {:ok, ast} -> walk(ast, new_scope(file), [])
      {:error, _} -> []
    end
    |> Enum.reverse()
  end

  defp new_scope(file),
    do: %{file: file, module: %{}, describe: %{}, pending: %{}, attrs: %{}}

  defp walk({:__block__, _, exprs}, scope, acc), do: walk_all(exprs, scope, acc) |> elem(1)
  defp walk(expr, scope, acc), do: walk_all([expr], scope, acc) |> elem(1)

  defp walk_all(exprs, scope, acc) do
    Enum.reduce(exprs, {scope, acc}, fn expr, {scope, acc} -> step(expr, scope, acc) end)
  end

  defp step({:defmodule, _, [_name, [do: body]]}, scope, acc),
    do: {scope, walk(body, new_scope(scope.file), acc)}

  defp step({:@, _, [{:moduletag, _, [tags]}]}, scope, acc),
    do: {%{scope | module: merge_tags(scope.module, tags, scope)}, acc}

  defp step({:@, _, [{:describetag, _, [tags]}]}, scope, acc),
    do: {%{scope | describe: merge_tags(scope.describe, tags, scope)}, acc}

  defp step({:@, _, [{:tag, _, [tags]}]}, scope, acc),
    do: {%{scope | pending: merge_tags(scope.pending, tags, scope)}, acc}

  defp step({:@, _, [{name, _, [value]}]}, scope, acc) when is_atom(name),
    do: {%{scope | attrs: Map.put(scope.attrs, name, value)}, acc}

  defp step({:describe, _, [_name, [do: body]]}, scope, acc) do
    inner = %{scope | describe: %{}, pending: %{}}
    {_, acc} = walk_all(block(body), inner, acc)
    {%{scope | pending: %{}}, acc}
  end

  defp step({kind, meta, [name | _]}, scope, acc) when kind in [:test, :property] do
    tags = scope.module |> Map.merge(scope.describe) |> Map.merge(scope.pending)

    test = %{
      file: scope.file,
      line: meta[:line],
      name: name_text(name),
      keys: keys(tags),
      prefixes: prefixes(tags)
    }

    {%{scope | pending: %{}}, [test | acc]}
  end

  defp step({:for, _, args}, scope, acc) when is_list(args) do
    case List.last(args) do
      [{:do, body} | _] -> {scope, walk_all(block(body), scope, acc) |> elem(1)}
      _ -> {scope, acc}
    end
  end

  defp step({form, _, [_cond, clauses]}, scope, acc)
       when form in [:if, :unless] and is_list(clauses) do
    acc =
      Enum.reduce(Keyword.values(clauses), acc, fn body, acc ->
        walk_all(block(body), scope, acc) |> elem(1)
      end)

    {scope, acc}
  end

  defp step({:__block__, _, exprs}, scope, acc), do: walk_all(exprs, scope, acc)
  defp step(_expr, scope, acc), do: {scope, acc}

  defp block({:__block__, _, exprs}), do: exprs
  defp block(expr), do: [expr]

  defp merge_tags(tags, value, scope) when is_list(value) do
    Enum.reduce(value, tags, fn
      {key, v}, acc when is_atom(key) -> Map.put(acc, key, resolve(v, scope))
      key, acc when is_atom(key) -> Map.put(acc, key, true)
      _, acc -> acc
    end)
  end

  defp merge_tags(tags, key, _scope) when is_atom(key), do: Map.put(tags, key, true)
  defp merge_tags(tags, _other, _scope), do: tags

  defp resolve({:@, _, [{name, _, nil}]}, scope) when is_atom(name),
    do: Map.get(scope.attrs, name, :dynamic)

  defp resolve(value, _scope) when is_binary(value), do: value

  defp resolve({:<<>>, _, parts}, _scope) do
    {:interpolated, parts |> Enum.take_while(&is_binary/1) |> Enum.join()}
  end

  defp resolve(value, scope) when is_list(value), do: Enum.map(value, &resolve(&1, scope))
  defp resolve(value, _scope) when is_atom(value) or is_number(value), do: value
  defp resolve(_value, _scope), do: :dynamic

  defp keys(tags) do
    case tags[:subject] || tags[:scenario] do
      nil -> nil
      false -> nil
      [] -> nil
      value -> value |> List.wrap() |> Enum.map(&key_text/1)
    end
  end

  defp prefixes(tags) do
    case tags[:subject] || tags[:scenario] do
      value when value in [nil, false, []] -> []
      value -> for {:interpolated, prefix} <- List.wrap(value), prefix != "", do: prefix
    end
  end

  defp key_text(key) when is_binary(key), do: key
  defp key_text(_key), do: make_ref()

  defp name_text(name) when is_binary(name), do: name
  defp name_text(name), do: Macro.to_string(name)

  # -- the line scans --------------------------------------------------------

  defp line_scan(dir, files, match) do
    for file <- files,
        {line, n} <- Enum.with_index(lines(dir, file), 1),
        detail = match.(line),
        detail != nil,
        do: %{file: file, line: n, detail: detail}
  end

  defp app_ref(line) do
    case Regex.run(@app_ref, line) do
      [hit | _] -> "names the app: #{hit}"
      nil -> nil
    end
  end

  defp unexplained_sync(lines) do
    lines
    |> Enum.with_index(1)
    |> Enum.filter(fn {line, _} -> Regex.match?(@sync_use, line) end)
    |> Enum.reject(fn {_line, n} ->
      above = lines |> Enum.take(n - 1) |> Enum.reverse() |> Enum.find(&(String.trim(&1) != ""))
      above != nil and Regex.match?(@sync_reason, above)
    end)
    |> Enum.map(fn {line, n} -> {String.trim(line), n} end)
  end

  defp private(line) do
    cond do
      hit = Regex.run(~r{/(Users|home)/[^\s"'/]+}, line) ->
        "a local path: #{hd(hit)}"

      String.contains?(line, ".claude/worktrees") ->
        "a local path: .claude/worktrees"

      email = private_email(line) ->
        "a personal e-mail address: #{email}"

      host = private_host(line) ->
        "a private host: #{host}"

      Enum.any?(@credentials, &Regex.match?(&1, line)) ->
        "a credential"

      true ->
        nil
    end
  end

  defp private_email(line) do
    ~r/[A-Za-z0-9._%+\-}]+@((?:[A-Za-z0-9\-]+\.)+[A-Za-z]{2,})\b/
    |> Regex.scan(line)
    |> Enum.find_value(fn [email, domain] -> if reserved?(domain), do: nil, else: email end)
  end

  defp private_host(line) do
    ~r{\b[a-z][a-z0-9+.\-]*://(?:[^@/\s"'#]+@)?([A-Za-z0-9.\-]+)}
    |> Regex.scan(line)
    |> Enum.find_value(fn [_, host] -> if reserved?(host), do: nil, else: host end)
  end

  defp reserved?(host), do: AxonnGen.TestHygiene.reserved_host?(host)

  @declaration [
    ~r/^\s*defmodule\s+([\w.]+)/m,
    ~r/^\s*(?:def|defp|defmacro|defmacrop|defguard|defguardp|defdelegate)\s+([a-z_]\w*[?!]?)/m,
    ~r/^\s*@([a-z_]\w*)\s/m,
    ~r/(?<![:\w]):([a-z_]\w*[?!]?)/,
    ~r/\b([a-z_]\w*[?!]?):(?!:)/,
    ~r/"([a-z_]\w*)"\s*=>/,
    ~r/->>'([a-z_]\w*)'/
  ]
  @stdlib_names ~w(CaptureLog capture_log CaptureIO capture_io named_captures)
  @word_list ~r/~w[(\[]([^)\]]*)[)\]]/
  @cli_flag ~r/(?<![\w-])--[a-z][a-z0-9-]*/
  @identifier ~r/(:|\.|@|")?\b([A-Za-z_][A-Za-z0-9_]*[?!]?)(:(?!:)|\(|")?/

  defp declared(dir) do
    [dir | path_deps(dir)]
    |> Enum.flat_map(&Path.wildcard(Path.join(&1, "lib/**/*.{ex,exs}")))
    |> Enum.flat_map(fn file ->
      text = File.read!(file)

      words =
        for [list] <- Regex.scan(@word_list, text, capture: :all_but_first),
            do: String.split(list)

      Enum.flat_map(@declaration, &Regex.scan(&1, text, capture: :all_but_first)) ++ words
    end)
    |> Kernel.++(@stdlib_names)
    |> List.flatten()
    |> Enum.flat_map(&String.split(&1, "."))
    |> MapSet.new()
  end

  defp path_deps(dir) do
    case File.read(Path.join(dir, "mix.exs")) do
      {:ok, mix} ->
        for [path] <- Regex.scan(~r/path:\s*"([^"]+)"/, mix, capture: :all_but_first),
            do: Path.expand(path, dir)

      {:error, _} ->
        []
    end
  end

  defp without_declared(text, declared) do
    text =
      Regex.replace(@word_list, text, fn whole, list ->
        kept = list |> String.split() |> Enum.reject(&MapSet.member?(declared, &1))
        String.replace(whole, list, Enum.join(kept, " "))
      end)

    text = Regex.replace(@cli_flag, text, "")

    Regex.replace(@identifier, text, fn whole, pre, name, post ->
      if declared?(declared, name) and identifier?(pre, name, post),
        do: pre <> post,
        else: whole
    end)
  end

  defp declared?(declared, name),
    do:
      MapSet.member?(declared, name) or MapSet.member?(declared, String.trim_trailing(name, "!"))

  defp identifier?("\"", _name, post), do: post == "\""

  defp identifier?(pre, name, post) do
    pre != "" or post in [":", "("] or String.contains?(name, "_") or
      String.upcase(String.first(name)) == String.first(name)
  end

  defp vocabulary_ceiling(dir) do
    root = Path.expand("../..", __DIR__)
    path = Path.join(root, Ops.FrameworkVocabulary.baseline_path())
    rel = Path.relative_to(Path.join(Path.expand(dir), "test"), root)

    with {:ok, text} <- File.read(path),
         {:ok, ceiling} <- Map.fetch(Ops.FrameworkVocabulary.read_paths(text), rel) do
      ceiling
    else
      _ -> 0
    end
  end

  # -- files -----------------------------------------------------------------

  defp sources(dir), do: dir |> files() |> Enum.filter(&(Path.extname(&1) in @source_exts))

  defp text_files(dir) do
    Enum.filter(files(dir), fn file -> String.valid?(File.read!(Path.join(dir, file))) end)
  end

  defp files(dir) do
    dir
    |> Path.join("test/**/*")
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Enum.map(&Path.relative_to(&1, dir))
    |> Enum.sort()
  end

  defp line_total(dir, file) do
    case lines(dir, file) do
      [] -> 0
      lines -> if List.last(lines) == "", do: length(lines) - 1, else: length(lines)
    end
  end

  defp lines(dir, file), do: dir |> Path.join(file) |> File.read!() |> String.split("\n")
end
