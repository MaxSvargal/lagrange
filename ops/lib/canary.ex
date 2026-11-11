defmodule Ops.Canary do
  @moduledoc """
  Builds each product of `ops/canary.exs` against a Lagrange checkout: a
  clone, or a copy of an in-repo product, under `tmp/canary/`, then `deps.get` in the dev and test envs and
  `compile --warnings-as-errors`, which stop at a failure, then `usage_rules.sync
  --yes` when `mix.exs` holds a `usage_rules:` config, as `mix
  lagrange.upgrade` runs it after the pin moves, `precommit --all` and
  `test`, each run whatever the others did, all with `LAGRANGE_PATH` and `GATEHOUSE_PATH` set
  (`testing/FR-295`, `testing/FR-1176`). A failure warns and names every failed step; a product
  that cannot be fetched is skipped (`testing/FR-923`). A product declared
  `blocking: true` fails the step instead (`testing/FR-295`).

  The push gate builds only the blocking products; the rest build after the
  push lands, started by `packages/gatehouse/priv/githooks/pre-push`. While that hook starts no run
  after the push, the gate builds every product as before.
  """

  # A path dependency's `only: :test` children are fetched only under the
  # test env, where `precommit` and `test` run.
  @setup [
    {"deps.get", ["deps.get"], nil},
    {"deps.get", ["deps.get"], "test"},
    {"compile", ["compile", "--warnings-as-errors"], nil}
  ]
  @checks [
    {"usage_rules.sync", ["usage_rules.sync", "--yes"]},
    {"precommit", ["precommit", "--all"]},
    {"test", ["test"]}
  ]
  @skills_config ~r/\busage_rules:/
  @unset ~w(MIX_ENV MIX_TARGET MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_EXS MIX_LOCKFILE LAGRANGE_PREPUSH)
  @tail 30
  @gate_failure ~r/precommit: \d+ failed, \d+ skipped: ([^\n]+)/
  @after_push "mix lagrange.canary --after-push"
  @identity ~w(-c user.name=canary -c user.email=canary@localhost -c commit.gpgsign=false -c core.hooksPath=/dev/null)

  @doc """
  The products `root`'s `ops/canary.exs` names, each `[git: source, ref: ref]` or `[path: dir]`, a
  directory of `root` copied from its `HEAD` with no clone (`testing/FR-1176`), and an optional `blocking: true`.
  A product the loop host mirrors, a bare `<product>.git` under `mirrors` (`LAGRANGE_CANARY_MIRRORS`),
  is fetched from the mirror, since the host holds no credentials for the declared address.
  """
  def products(root, mirrors \\ System.get_env("LAGRANGE_CANARY_MIRRORS")) do
    root
    |> Path.join("ops/canary.exs")
    |> Code.eval_file()
    |> elem(0)
    |> Map.new(fn {product, source} -> {product, mirrored(product, source, mirrors)} end)
  end

  defp mirrored(_product, source, mirrors) when mirrors in [nil, ""], do: source

  defp mirrored(product, source, mirrors) do
    mirror = Path.join(mirrors, "#{product}.git")
    if File.dir?(mirror), do: Keyword.put(source, :git, mirror), else: source
  end

  @doc """
  The products the push gate builds: the blocking ones when `root`'s
  `packages/gatehouse/priv/githooks/pre-push` starts the run after the push, else every one.
  """
  def in_push(root) do
    if after_push?(root),
      do: Map.filter(products(root), fn {_product, source} -> source[:blocking] end),
      else: products(root)
  end

  defp after_push?(root) do
    case File.read(Path.join(root, "packages/gatehouse/priv/githooks/pre-push")) do
      {:ok, hook} -> String.contains?(hook, @after_push)
      {:error, _} -> false
    end
  end

  @doc """
  One result per product, `%{product:, status: :ok | :fail | :skipped, step:,
  commit:, output:, blocking:}`: the last step run or every failed one,
  Lagrange's commit, the tail of each failed step's output, and whether a
  failure fails the gate.
  """
  def run(products, root, dir) do
    commit = commit(root)

    products
    |> Enum.sort()
    |> Task.async_stream(
      fn {product, source} ->
        checkout = Path.join(dir, to_string(product))

        {status, step, output} =
          case fetch(source, checkout, root) do
            :ok -> build(checkout, root, product)
            {:error, output} -> {:skipped, "fetch", tail(output)}
          end

        %{
          product: to_string(product),
          status: status,
          step: step,
          commit: commit,
          output: output,
          blocking: Keyword.get(source, :blocking, false)
        }
      end,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, result} -> result end)
  end

  @doc "`result` as its `ok|fail|skipped PRODUCT STEP` line, a failure followed by its output."
  def line(%{status: :ok} = result), do: headline(result)
  def line(result), do: headline(result) <> "\n" <> indent(result.output)

  defp headline(%{status: status, product: product, step: step, commit: commit}),
    do: "#{status} #{product} #{step} (lagrange #{commit})"

  @doc """
  The prepush report: every product's line, then the step's outcome. A
  blocking product that failed or was not fetched is `{:error, lines}`, else a
  failed product is `{:warned, lines}`, naming each package the pushed range
  changed with no Breaking entry in its CHANGELOG (`testing/FR-1044`), else an
  unfetched one is `{:skipped, lines}`; `LAGRANGE_CANARY=0` skips it. It fails
  the gate only for a blocking product or with `removed/2`'s refusal, which
  runs first and under `LAGRANGE_CANARY=0` too.
  """
  @spec report(Path.t(), String.t() | nil) ::
          :ok | {:error, String.t()} | {:warned, String.t()} | {:skipped, String.t()}
  def report(root, switch \\ System.get_env("LAGRANGE_CANARY")) do
    with :ok <- removed(root, Path.join(root, "tmp/canary")), do: build_report(root, switch)
  end

  defp build_report(_root, "0") do
    Mix.shell().info("canary: skipped (LAGRANGE_CANARY=0)")
    {:skipped, "LAGRANGE_CANARY=0"}
  end

  defp build_report(root, _switch) do
    case in_push(root) do
      products when products == %{} ->
        Mix.shell().info("canary: no blocking product, the rest run after the push")
        :ok

      products ->
        results = run(products, root, Path.join(root, "tmp/canary"))
        print(results)
        outcome(results, root, base(root))
    end
  end

  defp print(results) do
    for result <- results do
      color = if result.status == :ok, do: :green, else: :yellow
      Mix.shell().info([color, "canary: " <> line(result)])
    end
  end

  defp outcome(results, root, base) do
    blocking =
      for %{blocking: true, status: status} = result <- results,
          status != :ok,
          do: headline(result)

    fails = for %{status: :fail} = result <- results, do: headline(result)
    skips = for %{status: :skipped} = result <- results, do: headline(result)
    missing = if fails == [], do: [], else: missing_breaking(root, base)

    unless missing == [],
      do: Mix.shell().info([:yellow, "canary: " <> breaking_line(missing)])

    cond do
      blocking != [] -> {:error, "a blocking product did not pass: " <> Enum.join(blocking, "; ")}
      fails != [] -> {:warned, Enum.join(fails ++ skips ++ breaking(missing), "; ")}
      skips != [] -> {:skipped, Enum.join(skips, "; ")}
      true -> :ok
    end
  end

  @doc """
  The run after a push (`testing/FR-295`): waits up to `wait_ms:` (ten
  minutes) for `origin`'s `main` to be `sha`, then, inside `hold:` (the
  machine's heavy-run lock), builds the non-blocking products against a
  detached worktree of `sha` under `tmp/canary/lagrange` and appends a
  `canary` row to the catch ledger, `warned` when a product failed
  (`testing/FR-923`). `since:` is the remote's `main` before the push, the
  base of the Breaking report. A push that does not land builds nothing.
  """
  @spec after_push(Path.t(), String.t(), keyword()) ::
          :ok | :not_landed | {:warned, String.t()} | {:skipped, String.t()}
  def after_push(root, sha, opts \\ []) do
    wait_ms = Keyword.get(opts, :wait_ms, 600_000)
    every_ms = Keyword.get(opts, :every_ms, 5_000)
    hold = Keyword.get(opts, :hold, &Gatehouse.HeavyRun.hold/2)
    deadline = System.monotonic_time(:millisecond) + wait_ms
    full = rev(root, sha <> "^{commit}") || sha

    if landed?(root, full, deadline, every_ms) do
      hold.("canary after the push of #{String.slice(full, 0, 9)}", fn ->
        build_landed(root, full, opts[:since])
      end)
    else
      Mix.shell().info([:yellow, "canary: #{sha} did not land, nothing run"])
      :not_landed
    end
  end

  defp landed?(root, sha, deadline, every_ms) do
    cond do
      remote_main(root) == sha ->
        true

      System.monotonic_time(:millisecond) + every_ms > deadline ->
        false

      true ->
        Process.sleep(every_ms)
        landed?(root, sha, deadline, every_ms)
    end
  end

  defp remote_main(root) do
    case System.cmd("git", ["ls-remote", "origin", "refs/heads/main"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} -> out |> String.split() |> List.first()
      _unreachable -> nil
    end
  end

  defp build_landed(root, sha, since) do
    dir = Path.join(root, "tmp/canary")
    checkout = Path.join(dir, "lagrange")
    started = System.monotonic_time(:millisecond)
    :ok = check_out(root, checkout, sha)

    products = Map.reject(products(checkout), fn {_product, source} -> source[:blocking] end)
    results = run(products, checkout, dir)
    print(results)
    outcome = outcome(results, checkout, since && rev(checkout, since <> "^{commit}"))
    seconds = (System.monotonic_time(:millisecond) - started) / 1000
    log = Path.join(dir, "#{sha}.log")

    {status, message} =
      case outcome do
        :ok ->
          {:ok, nil}

        {status, found} ->
          {status, if(File.exists?(log), do: "#{found}; log #{log}", else: found)}
      end

    step = %Gatehouse.Step{name: "canary", run: nil, fix: nil}
    result = %Gatehouse.Result{step: step, status: status, seconds: seconds, message: message}
    Gatehouse.Catches.record(checkout, "canary", [result])
    Mix.shell().info([color(status), "canary: #{status} after the push of #{commit(checkout)}"])
    outcome
  end

  defp check_out(root, checkout, sha) do
    reused? =
      File.exists?(Path.join(checkout, ".git")) and
        git(["checkout", "--quiet", "--detach", "--force", sha], checkout) == :ok

    unless reused? do
      File.rm_rf!(checkout)
      :ok = git(["worktree", "prune"], root)
      :ok = git(["worktree", "add", "--quiet", "--detach", "--force", checkout, sha], root)
    end

    git(["clean", "-fdq"], checkout)
  end

  defp color(:ok), do: :green
  defp color(_status), do: :yellow

  @doc """
  Prints the newest `canary` row of the catch ledger, the last landed
  commit's run after the push, `warned` in yellow (`testing/FR-295`);
  nothing when there is none.
  """
  @spec print_last(Path.t()) :: :ok
  def print_last(root) do
    with path when is_binary(path) <- Gatehouse.Catches.path(root),
         {:ok, text} <- File.read(path),
         [time, _gate, _step, status, _seconds, head | found] <- last_row(text) do
      Mix.shell().info([
        if(status == "ok", do: :green, else: :yellow),
        "canary after the push: #{status} at #{head} (#{time})",
        Enum.map(found, &(": " <> &1))
      ])
    end

    :ok
  end

  defp last_row(text) do
    text
    |> String.split("\n", trim: true)
    |> Enum.map(&String.split(&1, "\t"))
    |> Enum.filter(&match?([_time, "canary" | _], &1))
    |> List.last()
  end

  @doc """
  Refuses a pushed range that removes a package a product still names
  (`testing/FR-1043`). The range runs from the merge base of `@{push}`, else
  `origin/main`, to `HEAD`; a package is a `mix.exs` under `packages/` that
  no other package holds. Each product is fetched into `dir` and its root
  `mix.exs` and, under its `apps_path:`, each app's `mix.exs` are read as code,
  never built (`testing/FR-1064`). A product that cannot be fetched is printed as unchecked.
  """
  @spec removed(Path.t(), Path.t()) :: :ok | {:error, String.t()}
  def removed(root, dir) do
    with base when is_binary(base) <- base(root),
         [_ | _] = removed <- removed_packages(root, base) do
      refuse(removed, products(root), root, dir)
    else
      _ -> :ok
    end
  end

  defp refuse(removed, products, root, dir) do
    read =
      products
      |> Enum.sort()
      |> Task.async_stream(
        fn {product, source} ->
          checkout = Path.join(dir, to_string(product))

          case fetch(source, checkout, root) do
            :ok -> {product, named_deps(checkout)}
            {:error, _} -> {product, :unchecked}
          end
        end,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, result} -> result end)

    for {product, :unchecked} <- read,
        do: Mix.shell().info([:yellow, "canary: #{product}: unchecked, could not fetch it"])

    refusals =
      for %{package: package, commit: commit, dir: package_dir} <- removed,
          {product, deps} when is_list(deps) <- read,
          {^package, file, line} <- deps,
          do:
            "#{product} #{file}:#{line} names #{package}, which #{commit} removes (#{package_dir})"

    for %{package: package, commit: commit} <- removed,
        not Enum.any?(read, fn {_, deps} ->
          is_list(deps) and List.keymember?(deps, package, 0)
        end),
        do: Mix.shell().info("canary: #{package} (removed by #{commit}) is named by no product")

    if refusals == [] do
      :ok
    else
      {:error,
       "canary: refused, the push removes a package a product names:\n" <>
         Enum.map_join(refusals, "\n", &("  " <> &1)) <>
         "\nDrop the dependency in the product first; the push waits for it."}
    end
  end

  defp breaking([]), do: []
  defp breaking(missing), do: [breaking_line(missing)]

  defp breaking_line(missing), do: "no Breaking entry: " <> Enum.join(missing, ", ")

  # The packages whose `lib`, `priv` or `mix.exs` the pushed range changed and
  # whose CHANGELOG.md gained no line under `### Breaking` (`testing/FR-1044`).
  defp missing_breaking(root, base) do
    with true <- is_binary(base),
         {out, 0} <-
           System.cmd("git", ["diff", "--name-only", base, "HEAD", "--", "packages"], cd: root) do
      paths = String.split(out, "\n", trim: true)

      for dir <- root |> package_files("HEAD") |> Enum.map(&Path.dirname/1),
          Enum.any?(paths, &shipped?(&1, dir)),
          not breaking_added?(root, base, dir),
          do: Path.basename(dir)
    else
      _ -> []
    end
  end

  defp shipped?(path, dir),
    do: path == dir <> "/mix.exs" or String.starts_with?(path, [dir <> "/lib/", dir <> "/priv/"])

  defp breaking_added?(root, base, dir) do
    args = ["diff", "--unified=1000000", base, "HEAD", "--", dir <> "/CHANGELOG.md"]
    {diff, 0} = System.cmd("git", args, cd: root)

    diff
    |> String.split("\n")
    |> Enum.drop_while(&(not String.starts_with?(&1, "@@")))
    |> Enum.reduce_while(nil, fn
      <<mark, "### ", heading::binary>>, _ when mark in [?+, ?\s] ->
        {:cont, heading}

      <<mark, "## ", _::binary>>, _ when mark in [?+, ?\s] ->
        {:cont, nil}

      "+" <> line, "Breaking" ->
        if String.trim(line) == "", do: {:cont, "Breaking"}, else: {:halt, :added}

      _, heading ->
        {:cont, heading}
    end)
    |> Kernel.==(:added)
  end

  defp base(root) do
    with true <- File.dir?(root),
         upstream when is_binary(upstream) <-
           Enum.find_value(["@{push}", "refs/remotes/origin/main"], &rev(root, &1)),
         {sha, 0} <- System.cmd("git", ["merge-base", upstream, "HEAD"], cd: root) do
      String.trim(sha)
    else
      _ -> nil
    end
  end

  defp rev(root, name) do
    case System.cmd("git", ["rev-parse", "--verify", "--quiet", name],
           cd: root,
           stderr_to_stdout: true
         ) do
      {sha, 0} -> String.trim(sha)
      _ -> nil
    end
  end

  defp removed_packages(root, base) do
    now = MapSet.new(package_files(root, "HEAD"))

    for path <- package_files(root, base), path not in now do
      %{
        package: app(root, base, path),
        dir: Path.dirname(path),
        commit: removing_commit(root, base, path)
      }
    end
  end

  defp package_files(root, rev) do
    {out, 0} =
      System.cmd("git", ["ls-tree", "-r", "--name-only", rev, "--", "packages"], cd: root)

    files =
      for path <- String.split(out, "\n", trim: true), Path.basename(path) == "mix.exs", do: path

    dirs = Enum.map(files, &Path.dirname/1)
    Enum.reject(files, &nested?(&1, dirs))
  end

  defp nested?(file, dirs),
    do: Enum.any?(dirs, &(&1 != Path.dirname(file) and String.starts_with?(file, &1 <> "/")))

  defp app(root, base, path) do
    {text, 0} = System.cmd("git", ["show", "#{base}:#{path}"], cd: root)

    found =
      with {:ok, ast} <- Code.string_to_quoted(text) do
        ast
        |> Macro.prewalk(nil, fn
          {:app, app} = node, nil when is_atom(app) -> {node, app}
          node, acc -> {node, acc}
        end)
        |> elem(1)
      end

    if is_atom(found) and found != nil,
      do: found,
      else: path |> Path.dirname() |> Path.basename() |> String.to_atom()
  end

  defp removing_commit(root, base, path) do
    args = [
      "log",
      "--format=%h",
      "--no-renames",
      "--diff-filter=D",
      "-1",
      "#{base}..HEAD",
      "--",
      path
    ]

    {sha, 0} = System.cmd("git", args, cd: root)
    String.trim(sha)
  end

  # The product's Mix projects as Mix loads them: the root `mix.exs` and, under
  # a root `apps_path:`, each `<apps_path>/*/mix.exs` (`testing/FR-1064`).
  defp named_deps(checkout) do
    files =
      case File.read(Path.join(checkout, "mix.exs")) do
        {:ok, text} -> ["mix.exs" | apps(checkout, apps_path(checkout, text))]
        {:error, _} -> []
      end

    for file <- files,
        {app, line} <- deps_in(File.read!(Path.join(checkout, file))),
        do: {app, file, line}
  end

  defp apps(_checkout, nil), do: []

  defp apps(checkout, apps_path) do
    checkout
    |> Path.join(apps_path)
    |> Path.join("*/mix.exs")
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, checkout))
    |> Enum.sort()
  end

  defp apps_path(checkout, text) do
    with {:ok, ast} <- Code.string_to_quoted(text),
         {_, [_ | _] = values} <- Macro.prewalk(ast, [], &project_apps_path/2) do
      case values do
        [path | _] when is_binary(path) ->
          path

        _dynamic ->
          Mix.shell().info(
            "canary: #{Path.basename(checkout)}: apps_path is not a literal, read as \"apps\""
          )

          "apps"
      end
    else
      _ -> nil
    end
  end

  defp project_apps_path({:def, _, [{:project, _, _}, body]} = node, acc) do
    {_, found} =
      Macro.prewalk(body, acc, fn
        {:apps_path, value} = pair, found -> {pair, [value | found]}
        other, found -> {other, found}
      end)

    {node, found}
  end

  defp project_apps_path(node, acc), do: {node, acc}

  defp deps_in(text) do
    case Code.string_to_quoted(text, literal_encoder: &{:ok, {:__block__, &2, [&1]}}) do
      {:ok, ast} ->
        ast
        |> Macro.prewalk([], fn
          {:__block__, meta, [{{:__block__, _, [app]}, _}]} = node, acc when is_atom(app) ->
            {node, [{app, meta[:line]} | acc]}

          {:{}, meta, [{:__block__, _, [app]} | _]} = node, acc when is_atom(app) ->
            {node, [{app, meta[:line]} | acc]}

          node, acc ->
            {node, acc}
        end)
        |> elem(1)
        |> Enum.reverse()

      {:error, _} ->
        []
    end
  end

  @doc """
  The pushed range and the commit each product the push gate builds resolves to,
  `"<base>..<head>;<product>=<sha>,..."`, as one string for the step's ledger row;
  `nil` when the range has no base or a product's commit cannot be read
  (`testing/FR-923`, `testing/FR-1063`).
  """
  @spec stamp(Path.t()) :: String.t() | nil
  def stamp(root) do
    resolved =
      for {product, source} <- Enum.sort(in_push(root)) do
        {product, resolve(source, root)}
      end

    with base when is_binary(base) <- base(root),
         head when is_binary(head) <- rev(root, "HEAD"),
         true <- Enum.all?(resolved, &elem(&1, 1)) do
      "#{base}..#{head};" <>
        Enum.map_join(resolved, ",", fn {product, sha} -> "#{product}=#{sha}" end)
    else
      _ -> nil
    end
  end

  defp resolve(source, root) do
    if source[:path], do: rev(root, "HEAD:" <> source[:path]), else: remote(source, root)
  end

  defp remote(source, root) do
    args = ["ls-remote", location(source[:git], root), Keyword.fetch!(source, :ref)]

    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {output, 0} -> output |> String.split() |> List.first()
      _unreachable -> nil
    end
  end

  defp location(source, root) do
    if File.dir?(Path.expand(source, root)), do: Path.expand(source, root), else: source
  end

  defp fetch(source, checkout, root) do
    if source[:path],
      do: copy(source[:path], checkout, root),
      else: clone_ref(source, checkout, root)
  end

  # The product as the checkout's commit holds it, in a repository of its own like a clone.
  defp copy(path, checkout, root) do
    archive = checkout <> ".tar"
    File.mkdir_p!(checkout)

    for entry <- File.ls!(checkout),
        entry not in ["deps", "_build"],
        do: File.rm_rf!(Path.join(checkout, entry))

    with :ok <- git(["archive", "--output", archive, "HEAD:" <> path], root),
         :ok <- untar(archive, checkout),
         :ok <- git(["init", "--quiet"], checkout),
         :ok <- git(["add", "--all"], checkout) do
      git(@identity ++ ["commit", "--quiet", "--message", "#{path} at #{commit(root)}"], checkout)
    end
  end

  defp untar(archive, checkout) do
    result = :erl_tar.extract(String.to_charlist(archive), cwd: String.to_charlist(checkout))
    File.rm(archive)
    with {:error, reason} <- result, do: {:error, inspect(reason)}
  end

  defp clone_ref(source, checkout, root) do
    ref = Keyword.fetch!(source, :ref)

    with :ok <- clone(source[:git], checkout, root),
         :ok <- git(["fetch", "--quiet", "origin", ref], checkout),
         :ok <- git(["checkout", "--quiet", "--force", "FETCH_HEAD"], checkout) do
      git(["clean", "-fdq"], checkout)
    end
  end

  defp clone(source, checkout, root) do
    if File.dir?(Path.join(checkout, ".git")) do
      :ok
    else
      File.mkdir_p!(Path.dirname(checkout))
      git(["clone", "--quiet", "--no-checkout", location(source, root), checkout], root)
    end
  end

  defp git(args, cd) do
    case System.cmd("git", args, cd: cd, stderr_to_stdout: true) do
      {_, 0} -> :ok
      {output, _} -> {:error, output}
    end
  end

  defp build(checkout, root, product) do
    env = [
      {"LAGRANGE_PATH", root},
      {"GATEHOUSE_PATH", Path.join(root, "packages")}
      | Enum.map(@unset, &{&1, nil})
    ]

    skills? = checkout |> Path.join("mix.exs") |> File.read!() |> String.match?(@skills_config)
    checks = Enum.reject(@checks, &(elem(&1, 0) == "usage_rules.sync" and not skills?))

    with :ok <- setup(checkout, env) do
      failures =
        for {step, args} <- checks,
            {output, status} = mix(args, checkout, env),
            status != 0,
            do:
              {named(step, output),
               unmirrored(step, product, checkout, output, root) <> tail(output)}

      case failures do
        [] ->
          {:ok, checks |> List.last() |> elem(0), ""}

        _ ->
          {:fail, Enum.map_join(failures, ", ", &elem(&1, 0)),
           Enum.map_join(failures, "\n", fn {step, text} -> "#{step}:\n" <> text end)}
      end
    end
  end

  # A failing product test that reads Lagrange's tree with no row in
  # `ops/consumer_guards.exs` is named above the tail (`testing/FR-1075`).
  defp unmirrored("test", product, checkout, output, root) do
    product
    |> Ops.ConsumerGuards.unmirrored(checkout, output, Ops.ConsumerGuards.rows(root))
    |> Enum.map_join(fn path ->
      "unmirrored guard: #{path} reads Lagrange's tree and has no row in ops/consumer_guards.exs\n"
    end)
  end

  defp unmirrored(_step, _product, _checkout, _output, _root), do: ""

  defp setup(checkout, env) do
    Enum.reduce_while(@setup, :ok, fn {step, args, mix_env}, :ok ->
      case mix(args, checkout, List.keystore(env, "MIX_ENV", 0, {"MIX_ENV", mix_env})) do
        {_, 0} -> {:cont, :ok}
        {output, _} -> {:halt, {:fail, step, tail(output)}}
      end
    end)
  end

  defp mix(args, checkout, env),
    do: System.cmd("mix", args, cd: checkout, env: env, stderr_to_stdout: true)

  defp named(step, output) do
    case Regex.run(@gate_failure, output) do
      [_, failed] -> "#{step}: #{failed}"
      nil -> step
    end
  end

  defp commit(root) do
    case System.cmd("git", ["rev-parse", "--short", "HEAD"], cd: root, stderr_to_stdout: true) do
      {sha, 0} -> String.trim(sha)
      _ -> "unknown"
    end
  end

  defp tail(output),
    do:
      output
      |> String.trim_trailing()
      |> String.split("\n")
      |> Enum.take(-@tail)
      |> Enum.join("\n")

  defp indent(text), do: text |> String.split("\n") |> Enum.map_join("\n", &("  " <> &1))
end
