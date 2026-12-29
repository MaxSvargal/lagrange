defmodule Gatehouse.Tests.SuiteChecks do
  @moduledoc """
  Static checks over a test tree and the seeded repeat check: an
  `async: false` whose `# Sync:` reason names no accepted resource
  (`testing/FR-081`), a key two tests hold, a private path, address or
  credential, the rows of `dir/test.ceiling` (`lines N`, `sync N`,
  `unkeyed N`, `quarantine N`) and a row there no check reads
  (`testing/FR-303`), and the retired helpers of
  `dir/retired_helpers.ceiling` (`:retired`, `Gatehouse.Tests.RetiredHelpers`,
  `testing/FR-1838`). A tree is `dir/test`; one that holds no test is a
  reported finding of `:overlap`, not a pass (`verification/FR-1001`).
  """
  @moduledoc tier: :public

  @checks [:overlap, :sync, :private, :stale, :retired]
  @ceiling_keys ~w(lines sync unkeyed quarantine wall polls)
  @source_exts ~w(.ex .exs)
  @sync_use ~r/^\s*use\s+[\w.]+.*\basync:\s*false/
  @sync_reason ~r/^\s*#\s*Sync:\s*(\S.*)$/
  @intrinsic_reasons ~w(compiles_modules node_cwd production_host)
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

  @doc "`{hard, reported}`: the findings that fail a gate and the ceiling findings that do not."
  @spec split([finding()]) :: {[finding()], [finding()]}
  def split(findings), do: Enum.split_with(findings, &(!Map.get(&1, :report, false)))

  @doc "The checks `findings/2` runs."
  def checks, do: @checks

  @doc "The package or app directory under `root` that holds `path`, or `nil`."
  def owner(path, dirs) do
    Enum.find(dirs, &String.starts_with?(path, &1 <> "/"))
  end

  @doc "Every finding of `check` over `dir/test`, as `%{file, line, detail}` with `file` relative to `dir`."
  @spec findings(Path.t(), atom(), keyword()) :: [finding()]
  def findings(dir, check, opts \\ [])

  def findings(dir, :private, _opts), do: line_scan(dir, text_files(dir), &private/1)

  def findings(dir, :retired, opts), do: Gatehouse.Tests.RetiredHelpers.found(dir, opts)

  def findings(dir, :stale, _opts) do
    with {:ok, text} <- File.read(Path.join(dir, "test.ceiling")),
         {[_ | _] = rows, _text} <- Gatehouse.Bookkeeping.stale(:keyed, text, &read?/1) do
      for row <- rows,
          do: %{
            file: "test.ceiling",
            line: nil,
            detail: "#{row.key}: a row no check reads; drop it"
          }
    else
      _ -> []
    end
  end

  def findings(dir, :sync, _opts) do
    accepted = sync_reasons(dir)

    for file <- sources(dir),
        lines = lines(dir, file),
        {line, n, reason} <- serial_uses(lines, code_lines(lines)),
        detail = sync_detail(line, reason, accepted),
        detail != nil,
        do: %{file: file, line: n, detail: detail}
  end

  def findings(dir, :overlap, opts) do
    tests = tests(dir, Keyword.take(opts, [:key_tags]))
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

    read_none(dir, tests) ++ duplicates ++ unkeyed_findings(dir, unkeyed(tests), opts)
  end

  defp read_none(dir, []) do
    if File.dir?(Path.join(dir, "test")),
      do: [%{file: "test", line: nil, report: true, detail: "read 0 tests under test/"}],
      else: [%{file: nil, line: nil, report: true, detail: "read 0 tests: no test/ directory"}]
  end

  defp read_none(_dir, _tests), do: []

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

  defp read?(key), do: key in @ceiling_keys or String.starts_with?(key, "hygiene_")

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

  @doc """
  Every finding for the package at `dir`: each check and, when the run's
  diff touched the package (`touched?`, see `Gatehouse.Touched`), its
  ceiling (`verification/FR-1092`).
  """
  def report(dir, touched? \\ true) do
    checks = for check <- @checks, finding <- findings(dir, check), do: {check, finding}
    over = if touched?, do: over(dir, counts(dir)), else: []
    checks ++ for finding <- over, do: {:ceiling, finding}
  end

  # -- the repeat check ------------------------------------------------------

  @doc """
  Runs `mix test` in `dir` `runs` times, each with its own random seed, and
  returns each test that failed in some runs and passed in others, with one
  seed that failed it. A run that ran no test is not compared.

  `:files` limits the runs to those files. `:ports` names the environment
  variables each side-by-side run gets a free port in. `:side_by_side` compiles once and
  starts every seed at once, each its own partition, so its own database, and
  its own `TMPDIR` and free endpoint ports, with an even share of the
  schedulers as `--max-cases`, or `:max_cases`, from partition `:first_partition`
  (1 by default). `:slot`, `(kind, fun -> result)`, holds a budget slot
  around the compile and each seed; `compile: false` skips the compile a
  caller already ran and gives each seed `--no-compile`, so no seed rewrites the
  build's colocated assets; `:mix` names the executable. `:tmp_dir` tests run too: one tagged
  `tmp_dir: Gatehouse.Tests.TmpDir.run()` gets a folder of its own run. `:env` is added to each run's environment, and
  `:progress` receives a line as each seed finishes. `:deadline`, in
  milliseconds, stops a seed's run past it, killing its process tree; a seed
  stopped so, or whose `:slot` raised waiting, ran no tests.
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

    slot = Keyword.get(opts, :slot, fn _kind, fun -> fun.() end)
    mix = Keyword.get(opts, :mix, "mix")
    deadline = Keyword.get(opts, :deadline, :infinity)

    if opts[:side_by_side] do
      compile? = Keyword.get(opts, :compile, true)
      if compile?, do: compile!(dir, env, slot, mix)
      no_compile = if compile?, do: [], else: ["--no-compile"]

      cases = to_string(opts[:max_cases] || max(div(System.schedulers_online(), runs), 1))
      first = Keyword.get(opts, :first_partition, 1)

      seeds
      |> Enum.with_index(first)
      |> Task.async_stream(
        fn {seed, index} ->
          # `--no-deps-check`, not `--no-compile`, as the lanes run
          # (`testing/FR-1229`): the seed's compile is a no-op over the build
          # compiled above, so a suite's own in-process `Mix.Task.run("compile")`
          # stays one too. Under `--no-compile` that call compiles for real
          # from the test's working directory and drops the build from the
          # code path the seed's `elixir` children inherit.
          args = no_compile ++ ["--no-deps-check", "--max-cases", cases | files]
          tmp = Path.join(System.tmp_dir!(), "gatehouse-seed-#{System.pid()}-#{index}-#{seed}")
          File.mkdir_p!(tmp)

          result =
            try do
              slot.("lane", fn ->
                run_once(mix, dir, seed, args, deadline, [
                  {"MIX_TEST_PARTITION", "#{index}"},
                  {"TMPDIR", tmp} | free_ports(Keyword.get(opts, :ports, [])) ++ env
                ])
              end)
            rescue
              error in Mix.Error -> {:stopped, error.message}
            end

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
          result = run_once(mix, dir, seed, files, deadline, env),
          progress.(seed_done(seed, result, started)),
          {:ok, failed, _pool} <- [result],
          do: {seed, failed}
    end
  end

  @doc false
  def compile!(dir, env, slot \\ fn _kind, fun -> fun.() end, mix \\ "mix") do
    case slot.("compile", fn ->
           Gatehouse.Tests.DepBuilds.mark_stale(dir, env)
           System.cmd(mix, ["compile"], cd: dir, env: env, stderr_to_stdout: true)
         end) do
      {_out, 0} -> :ok
      {out, status} -> Mix.raise("`mix compile` in #{dir} exited #{status}:\n#{out}")
    end
  end

  # Below Linux's ephemeral range (32768-60999).
  @lane_ports 20_000..32_767

  @doc false
  def free_ports(names), do: Enum.map(names, &{&1, to_string(free_port())})

  defp free_port do
    size = Range.size(@lane_ports)
    step = :erlang.phash2(System.pid(), size) + System.unique_integer([:positive, :monotonic])
    port = @lane_ports.first + rem(step, size)

    case :gen_tcp.listen(port, reuseaddr: true) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        port

      {:error, _taken} ->
        free_port()
    end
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

      {:stopped, why} ->
        "seed #{seed} ran no tests after #{minutes} min: #{why}"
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
        case run_once("mix", dir, seed, [file], :infinity, env) do
          {:ok, failures, _pool} -> not Enum.any?(failures, &(&1.test == test))
          _no_run -> false
        end
      end)

    %{seeded: seeded, load: load}
  end

  @doc "The line printed for a `load` entry of `settle/3`."
  def load_line(%{test: test, seed: seed, detail: detail}) do
    first =
      (detail || "")
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.find("", &(&1 != ""))

    "load-sensitive: #{test} under --seed #{seed}: #{first}"
  end

  defp file(results, seed, test) do
    {_, failures} = List.keyfind(results, seed, 0)
    Enum.find_value(failures, &(&1.test == test && &1[:file]))
  end

  @doc "The `pool <repo>: ...` line a starved run prints, or nil."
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

  @doc false
  def run_once(mix, dir, seed, args, deadline, env) do
    case cmd(mix, ["test", "--seed", to_string(seed) | args], dir, env, deadline) do
      {:stopped, out} ->
        {:stopped,
         "stopped at its #{div(deadline, 1000)} s deadline; its output ended:\n#{tail(out)}"}

      {:ok, out} ->
        if ran?(out) do
          pool = pool_line(out)
          {:ok, Enum.map(failures(out), &Map.put(&1, :pool, pool)), pool}
        else
          {:error, tail(out)}
        end
    end
  end

  defp tail(out), do: out |> String.split("\n") |> Enum.take(-20) |> Enum.join("\n")

  @doc false
  def cmd(program, args, dir, env, :infinity) do
    {out, _status} = System.cmd(program, args, cd: dir, env: env, stderr_to_stdout: true)
    {:ok, out}
  end

  def cmd(program, args, dir, env, deadline) do
    port =
      Port.open({:spawn_executable, System.find_executable(program) || program}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: args,
        cd: dir,
        env: for({key, value} <- env, do: {~c"#{key}", if(value, do: ~c"#{value}", else: false)})
      ])

    await(port, deadline)
  end

  @doc false
  def await(port, deadline) do
    # ⚠️ A command that exits before this line closes its port: `Port.info/2` answers nil,
    # so there is no pid to kill, but its output and exit status are in the mailbox.
    pid =
      case Port.info(port, :os_pid) do
        {:os_pid, pid} -> pid
        nil -> nil
      end

    timer = Process.send_after(self(), {:deadline, port}, deadline)
    result = collect(port, pid, [])
    Process.cancel_timer(timer)

    receive do
      {:deadline, ^port} -> :ok
    after
      0 -> :ok
    end

    result
  end

  defp collect(port, pid, out) do
    receive do
      {^port, {:data, data}} ->
        collect(port, pid, [out | data])

      {^port, {:exit_status, _status}} ->
        {:ok, IO.iodata_to_binary(out)}

      {:deadline, ^port} ->
        kill_tree(pid)
        {:stopped, IO.iodata_to_binary(drain(port, out))}
    end
  end

  defp kill_tree(nil), do: :ok

  defp kill_tree(pid) do
    pids = pid |> Gatehouse.Tests.Watch.tree() |> Map.keys() |> Enum.map(&Integer.to_string/1)
    System.cmd("kill", ["-9" | pids], stderr_to_stdout: true)
    :ok
  end

  defp drain(port, out) do
    receive do
      {^port, {:data, data}} -> drain(port, [out | data])
      {^port, {:exit_status, _status}} -> out
    after
      5000 -> out
    end
  end

  @doc false
  @spec ran?(String.t()) :: boolean()
  def ran?(out),
    do: Regex.match?(~r/\d+ (tests?|propert(y|ies)|doctests?)\b|Result: (\d+\/)?\d+ passed/, out)

  # ⚠️ ExUnit heads a failed property or doctest with its kind, `property` or `doctest`,
  # where a test has `test`.
  @doc false
  @spec failures(String.t()) :: [%{test: String.t(), file: String.t(), detail: String.t()}]
  def failures(out) do
    for block <- Regex.split(~r/^(?=\s+\d+\) (test|property|doctest) )/m, out),
        [_, name, file] <-
          [Regex.run(~r/\A\s+\d+\) ((?:test|property|doctest) .+ \(.+\))\n\s+(\S+?):\d+/, block)],
        do: %{test: name, file: file, detail: detail(block)}
  end

  # -- the overlap scan --------------------------------------------------------

  @doc """
  Every test under `dir/test` with its keys, read from the source: the first
  of the `key_tags:` option's tags it holds (`subject`, else `scenario`, by
  default), merged module < describe < test as ExUnit merges them. A test
  generated by a comprehension counts once; a key that is not a literal is
  held by that test alone; an interpolated key also lists its literal
  leading part in `prefixes`. `doubled` lists each tag key given twice at one
  level, of which ExUnit keeps the last. `files:` the files under `dir` to read, relative
  to it, when the caller already listed them; else `test/` is walked.
  """
  @spec tests(Path.t(), keyword()) :: [
          %{
            file: String.t(),
            line: integer(),
            name: String.t(),
            keys: [String.t()] | nil,
            prefixes: [String.t()],
            doubled: [%{tag: atom(), key: atom(), line: integer(), values: [String.t()]}]
          }
        ]
  def tests(dir, opts \\ []) do
    key_tags = opts[:key_tags] || %Gatehouse.Tests.Settings{}.key_tags

    for file <- opts[:files] || sources(dir),
        String.ends_with?(file, "_test.exs"),
        test <- read_tests(Path.join(dir, file), file, key_tags, opts[:cache]),
        do: test
  end

  defp read_tests(path, file, key_tags, true),
    do:
      Gatehouse.SourceCache.fetch(
        __MODULE__,
        {:tests, key_tags},
        path,
        &file_tests(&1, file, key_tags)
      )

  defp read_tests(path, file, key_tags, _cache),
    do: path |> File.read!() |> file_tests(file, key_tags)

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

  defp file_tests(source, file, key_tags) do
    case Code.string_to_quoted(source, columns: false, file: file) do
      {:ok, ast} -> walk(ast, new_scope(file, key_tags), [])
      {:error, _} -> []
    end
    |> Enum.reverse()
  end

  defp new_scope(file, key_tags),
    do: %{file: file, key_tags: key_tags, module: [], describe: [], pending: [], attrs: %{}}

  defp walk({:__block__, _, exprs}, scope, acc), do: walk_all(exprs, scope, acc) |> elem(1)
  defp walk(expr, scope, acc), do: walk_all([expr], scope, acc) |> elem(1)

  defp walk_all(exprs, scope, acc) do
    Enum.reduce(exprs, {scope, acc}, fn expr, {scope, acc} -> step(expr, scope, acc) end)
  end

  defp step({:defmodule, _, [_name, [do: body]]}, scope, acc),
    do: {scope, walk(body, new_scope(scope.file, scope.key_tags), acc)}

  defp step({:@, meta, [{:moduletag, _, [tags]}]}, scope, acc),
    do: {%{scope | module: scope.module ++ given(tags, :moduletag, meta, scope)}, acc}

  defp step({:@, meta, [{:describetag, _, [tags]}]}, scope, acc),
    do: {%{scope | describe: scope.describe ++ given(tags, :describetag, meta, scope)}, acc}

  defp step({:@, meta, [{:tag, _, [tags]}]}, scope, acc),
    do: {%{scope | pending: scope.pending ++ given(tags, :tag, meta, scope)}, acc}

  defp step({:@, _, [{name, _, [value]}]}, scope, acc) when is_atom(name),
    do: {%{scope | attrs: Map.put(scope.attrs, name, value)}, acc}

  defp step({:describe, _, [_name, [do: body]]}, scope, acc) do
    inner = %{scope | describe: [], pending: []}
    {_, acc} = walk_all(block(body), inner, acc)
    {%{scope | pending: []}, acc}
  end

  defp step({kind, meta, [name | _]}, scope, acc) when kind in [:test, :property] do
    levels = [scope.module, scope.describe, scope.pending]
    tags = for level <- levels, tag <- level, into: %{}, do: {tag.key, tag.value}

    test = %{
      file: scope.file,
      line: meta[:line],
      name: name_text(name),
      keys: keys(tags, scope.key_tags),
      prefixes: prefixes(tags, scope.key_tags),
      doubled: Enum.flat_map(levels, &doubled/1)
    }

    {%{scope | pending: []}, [test | acc]}
  end

  defp step({:for, _, args}, scope, acc) when is_list(args) do
    case List.last(args) do
      [{:do, body} | _] -> nested([body], scope, acc)
      _ -> {scope, acc}
    end
  end

  defp step({form, _, [_cond, clauses]}, scope, acc)
       when form in [:if, :unless] and is_list(clauses) do
    nested(Keyword.values(clauses), scope, acc)
  end

  defp step({:__block__, _, exprs}, scope, acc), do: walk_all(exprs, scope, acc)
  defp step(_expr, scope, acc), do: {scope, acc}

  # The first test inside takes the tags above the `for` or `if`.
  defp nested(bodies, scope, acc) do
    found = Enum.reduce(bodies, acc, &(walk_all(block(&1), scope, &2) |> elem(1)))
    {if(found == acc, do: scope, else: %{scope | pending: []}), found}
  end

  defp block({:__block__, _, exprs}), do: exprs
  defp block(expr), do: [expr]

  defp given(tags, tag, meta, scope) do
    pairs =
      Enum.flat_map(List.wrap(tags), fn
        {key, value} when is_atom(key) -> [{key, value}]
        key when is_atom(key) -> [{key, true}]
        _ -> []
      end)

    for {key, value} <- pairs do
      texts = value |> List.wrap() |> Enum.map(&Macro.to_string/1)
      %{tag: tag, key: key, line: meta[:line], value: resolve(value, scope), texts: texts}
    end
  end

  defp doubled(level) do
    for {key, [_, _ | _] = held} <- Enum.group_by(level, & &1.key) do
      last = List.last(held)
      %{tag: last.tag, key: key, line: last.line, values: Enum.flat_map(held, & &1.texts)}
    end
  end

  defp resolve({:@, _, [{name, _, nil}]}, scope) when is_atom(name),
    do: Map.get(scope.attrs, name, :dynamic)

  defp resolve(value, _scope) when is_binary(value), do: value

  defp resolve({:<<>>, _, parts}, _scope) do
    {:interpolated, parts |> Enum.take_while(&is_binary/1) |> Enum.join()}
  end

  defp resolve(value, scope) when is_list(value), do: Enum.map(value, &resolve(&1, scope))
  defp resolve(value, _scope) when is_atom(value) or is_number(value), do: value
  defp resolve(_value, _scope), do: :dynamic

  defp key_tag(tags, key_tags), do: Enum.find_value(key_tags, &tags[&1])

  defp keys(tags, key_tags) do
    case key_tag(tags, key_tags) do
      nil -> nil
      false -> nil
      [] -> nil
      value -> value |> List.wrap() |> Enum.map(&key_text/1)
    end
  end

  defp prefixes(tags, key_tags) do
    case key_tag(tags, key_tags) do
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

  @doc """
  The names a `# Sync:` reason may begin with (`testing/FR-081`): the
  intrinsic reasons and the resources `dir/test/shares.exs` declares.
  """
  @spec sync_reasons(Path.t()) :: [String.t()]
  def sync_reasons(dir) do
    path = Path.join(dir, "test/shares.exs")

    declared =
      if File.exists?(path),
        do: path |> Code.eval_file() |> elem(0) |> Keyword.keys() |> Enum.map(&Atom.to_string/1),
        else: []

    Enum.uniq(@intrinsic_reasons ++ declared)
  end

  defp code_lines(lines) do
    case lines |> Enum.join("\n") |> Code.string_to_quoted() do
      {:ok, ast} ->
        ast
        |> Macro.prewalk(MapSet.new(), fn
          {:use, meta, [_, opts]} = node, acc when is_list(opts) ->
            {node, if(opts[:async] == false, do: MapSet.put(acc, meta[:line]), else: acc)}

          node, acc ->
            {node, acc}
        end)
        |> elem(1)

      {:error, _} ->
        nil
    end
  end

  defp serial_uses(lines, code) do
    for {line, n} <- Enum.with_index(lines, 1),
        Regex.match?(@sync_use, line),
        code == nil or MapSet.member?(code, n) do
      above = lines |> Enum.take(n - 1) |> Enum.reverse() |> Enum.find(&(String.trim(&1) != ""))

      reason =
        case above && Regex.run(@sync_reason, above) do
          [_, reason] -> String.trim(reason)
          _ -> nil
        end

      {String.trim(line), n, reason}
    end
  end

  defp sync_detail(line, nil, _accepted),
    do: "async: false with no `# Sync:` reason above: #{line}"

  defp sync_detail(_line, reason, accepted) do
    names =
      reason
      |> String.split("--", parts: 2)
      |> hd()
      |> String.split(",")
      |> Enum.map(&String.trim/1)

    unless Enum.all?(names, &(&1 in accepted)),
      do: "a `# Sync:` reason must begin with #{Enum.join(accepted, ", ")}: #{reason}"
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

  @example_domains ~w(example.com example.org example.net)
  @reserved_tlds ~w(test example invalid localhost)
  @namespace_hosts ~w(www.w3.org)
  @documentation_nets ["192.0.2.", "198.51.100.", "203.0.113.", "127.", "0.0.0.0"]

  @doc "Whether `host` is loopback, reserved for documentation or tests, or has no dot."
  def reserved?("[" <> _ = host),
    do: host == "[::1]" or String.starts_with?(host, "[2001:db8")

  def reserved?(host) do
    host = String.downcase(String.trim_trailing(host, "."))
    tld = host |> String.split(".") |> List.last()

    tld in @reserved_tlds or host in @example_domains or host in @namespace_hosts or
      Enum.any?(@example_domains, &String.ends_with?(host, "." <> &1)) or
      Enum.any?(@documentation_nets, &String.starts_with?(host, &1)) or
      not String.contains?(host, ".")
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
