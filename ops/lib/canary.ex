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

  A host that sets `LAGRANGE_CANARY_PRODUCTS` builds only the git products it lists: another
  one is named with its `elsewhere:` text and never fetched (`testing/FR-1300`), and a listed
  product that cannot be fetched, or a listed name the file lacks, warns (`testing/FR-1301`).

  The push gate builds only the blocking products; the rest build on a host
  after the push lands (`deployment/FR-418`).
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
  @never_built_on_host [:axonn]
  @gate_failure ~r/precommit: \d+ failed, \d+ skipped: ([^\n]+)/
  @identity ~w(-c user.name=canary -c user.email=canary@localhost -c commit.gpgsign=false -c core.hooksPath=/dev/null)

  @doc """
  The products `root`'s `ops/canary.exs` names, each `[git: source, ref: ref]` or `[path: dir]`, a
  directory of `root` copied from its `HEAD` with no clone (`testing/FR-1176`), and an optional `blocking: true`.
  A product the loop host mirrors, a bare `<product>.git` under `mirrors` (`LAGRANGE_CANARY_MIRRORS`),
  is fetched from the mirror, since the host holds no credentials for the declared address.
  With `declared` (`LAGRANGE_CANARY_PRODUCTS`, comma-separated), a git product it does not list
  is marked `here: false`, a listed one `declared: true`, and a listed name the file lacks is
  added as `[missing: true]` (`testing/FR-1300`, `testing/FR-1301`).
  """
  def products(
        root,
        mirrors \\ System.get_env("LAGRANGE_CANARY_MIRRORS"),
        declared \\ System.get_env("LAGRANGE_CANARY_PRODUCTS")
      ) do
    declared = names(declared)
    file = root |> Path.join("ops/canary.exs") |> Code.eval_file() |> elem(0)

    file
    |> Map.new(fn {product, source} ->
      {product, product |> mirrored(source, mirrors) |> hosted(product, declared)}
    end)
    |> Map.merge(missing(file, declared))
  end

  defp names(nil), do: nil

  defp names(text),
    do:
      text
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

  defp hosted(source, _product, nil), do: source

  defp hosted(source, product, declared) do
    cond do
      source[:path] -> source
      to_string(product) in declared -> Keyword.put(source, :declared, true)
      true -> Keyword.put(source, :here, false)
    end
  end

  defp missing(_file, nil), do: %{}

  defp missing(file, declared) do
    known = file |> Map.keys() |> Enum.map(&to_string/1)

    for name <- declared,
        name not in known,
        into: %{},
        do: {String.to_atom(name), [missing: true]}
  end

  defp mirrored(_product, source, mirrors) when mirrors in [nil, ""], do: source

  defp mirrored(product, source, mirrors) do
    mirror = Path.join(mirrors, "#{product}.git")
    if File.dir?(mirror), do: Keyword.put(source, :git, mirror), else: source
  end

  @doc """
  The products the push gate builds: the blocking ones (`testing/FR-295`), and a name the
  host declares that the file lacks, which warns (`testing/FR-1301`).
  """
  def in_push(root),
    do:
      Map.filter(products(root), fn {_product, source} ->
        source[:blocking] || source[:missing]
      end)

  @doc """
  One result per product, `%{product:, status: :ok | :fail | :skipped | :elsewhere | :missing, step:,
  commit:, output:, blocking:}`: the last step run or every failed one,
  Lagrange's commit, the tail of each failed step's output, and whether a
  failure fails the gate. A product in `fetched` is not fetched again: its
  value is that fetch's result in this run (`testing/FR-1065`).
  """
  def run(products, root, dir, fetched \\ %{}) do
    commit = commit(root)

    products
    |> Enum.sort()
    |> Task.async_stream(
      fn {product, source} ->
        checkout = Path.join(dir, to_string(product))

        {status, step, output} = result(product, source, checkout, root, fetched)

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

  defp result(product, source, checkout, root, fetched) do
    cond do
      source[:missing] ->
        {:missing, "declared", "#{product} is declared on this host and is not in ops/canary.exs"}

      source[:here] == false ->
        {:elsewhere, "host",
         "#{product}: not on this host; checked by #{source[:elsewhere] || "elsewhere"}"}

      true ->
        case Map.get_lazy(fetched, product, fn -> fetch(source, checkout, root) end) do
          :ok -> build(checkout, root, product)
          {:error, output} -> unfetched(source, output)
        end
    end
  end

  defp unfetched(source, output) do
    if source[:declared],
      do: {:fail, "fetch #{source[:git]}, declared on this host", tail(output)},
      else: {:skipped, "fetch", tail(output)}
  end

  @doc "`result` as its `ok|fail|skipped PRODUCT STEP` line, a failure followed by its output."
  def line(%{status: :ok} = result), do: headline(result)
  def line(%{status: status} = result) when status in [:elsewhere, :missing], do: result.output
  def line(result), do: headline(result) <> "\n" <> indent(result.output)

  defp headline(%{status: status, output: output}) when status in [:elsewhere, :missing],
    do: output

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
    {result, fetched} = check_removed(root, Path.join(root, "tmp/canary"))
    with :ok <- result, do: build_report(root, switch, fetched)
  end

  defp build_report(_root, "0", _fetched) do
    Mix.shell().info("canary: skipped (LAGRANGE_CANARY=0)")
    {:skipped, "LAGRANGE_CANARY=0"}
  end

  defp build_report(root, _switch, fetched) do
    case in_push(root) do
      products when products == %{} ->
        Mix.shell().info("canary: no blocking product to build in the push")
        :ok

      products ->
        report_products(root, products, fetched)
    end
  end

  @doc """
  Builds `products` in `tmp/canary` of `root`, prints each result and returns the
  outcome (`testing/FR-295`): `{:error, _}` for a failed blocking product, `{:warned, _}` for
  another failed one, `{:skipped, _}` for one that could not be fetched, else `:ok`.
  The products in `fetched` reuse this run's fetch, as `run/4` says.
  """
  @spec report_products(Path.t(), map(), map()) ::
          :ok | {:error, String.t()} | {:warned, String.t()} | {:skipped, String.t()}
  def report_products(root, products, fetched \\ %{}) do
    results = run(products, root, Path.join(root, "tmp/canary"), fetched)
    print(results)
    outcome(results, root, base(root))
  end

  @doc """
  Builds the non-blocking products of the canary file as it stands at the landed commit `sha`,
  in a detached worktree of that commit under `tmp/landed/`, with the clones kept in `tmp/canary`
  (`testing/FR-295`). Prints each product's line and returns `{outcome, failed}`, the
  outcome as `report_products/2` gives it and `failed` the `PRODUCT:STEP` of each product that
  failed (a product that could not be fetched is in the outcome and the lines, not in `failed`); with `host: true` the products no host builds are skipped by name before any fetch; it never raises for a failing product and never builds a blocking one.
  """
  @spec landed(Path.t(), String.t(), keyword()) ::
          {:ok | {:warned, String.t()} | {:skipped, String.t()}, [String.t()]}
  def landed(root, sha, opts \\ []) do
    tree = Path.join([root, "tmp/landed", sha])
    File.rm_rf!(tree)
    File.mkdir_p!(Path.dirname(tree))
    :ok = git(["worktree", "prune"], root)

    with :ok <- git(["worktree", "add", "--detach", "--force", tree, sha], root) do
      try do
        products = tree |> products() |> Map.reject(fn {_name, source} -> source[:blocking] end)
        products = if opts[:host], do: without_never_built(products), else: products
        results = run(products, tree, Path.join(root, "tmp/canary"))
        print(results)

        {landed_outcome(results),
         for(
           r <- results,
           r.status == :fail,
           not String.starts_with?(r.step, "fetch"),
           do: "#{r.product}:#{r.step |> String.split(":") |> hd()}"
         )}
      after
        git(["worktree", "remove", "--force", tree], root)
      end
    else
      {:error, output} -> {{:skipped, "checkout #{sha}: " <> tail(output)}, ["lagrange:checkout"]}
    end
  end

  # The products no host builds, named here and nowhere else: a key in the canary file cannot
  # re-enable one (`deployment/FR-419`).
  defp without_never_built(products) do
    {never, rest} = Map.split(products, @never_built_on_host)

    for {name, _source} <- Enum.sort(never),
        do: Mix.shell().info("canary: #{name}: skipped on the host")

    rest
  end

  defp landed_outcome(results) do
    fails = for %{status: s} = result <- results, s in [:fail, :missing], do: headline(result)
    skips = for %{status: :skipped} = result <- results, do: headline(result)

    cond do
      fails != [] -> {:warned, Enum.join(fails ++ skips, "; ")}
      skips != [] -> {:skipped, Enum.join(skips, "; ")}
      true -> :ok
    end
  end

  defp print(results) do
    for result <- results do
      Mix.shell().info([color(result.status), "canary: " <> line(result)])
    end
  end

  defp color(:ok), do: :green
  defp color(:elsewhere), do: :normal
  defp color(_status), do: :yellow

  defp outcome(results, root, base) do
    blocking =
      for %{blocking: true, status: status} = result <- results,
          status != :ok,
          do: headline(result)

    fails = for %{status: s} = result <- results, s in [:fail, :missing], do: headline(result)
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
  Refuses a pushed range that removes a package a product still names
  (`testing/FR-1043`). The range runs from the merge base of `@{push}`, else
  `origin/main`, to `HEAD`; a package is a `mix.exs` under `packages/` that
  no other package holds. Each product is fetched into `dir` and its root
  `mix.exs` and, under its `apps_path:`, each app's `mix.exs` are read as code,
  never built (`testing/FR-1064`). A product that cannot be fetched is printed as unchecked.
  """
  @spec removed(Path.t(), Path.t()) :: :ok | {:error, String.t()}
  def removed(root, dir), do: root |> check_removed(dir) |> elem(0)

  # `removed/2`'s outcome with each product's fetch result, for the build of
  # the same run to reuse (`testing/FR-1065`).
  defp check_removed(root, dir) do
    with base when is_binary(base) <- base(root),
         [_ | _] = removed <- removed_packages(root, base) do
      refuse(removed, products(root), root, dir)
    else
      _ -> {:ok, %{}}
    end
  end

  defp refuse(removed, products, root, dir) do
    reads =
      products
      |> Enum.sort()
      |> Task.async_stream(
        fn {product, source} ->
          checkout = Path.join(dir, to_string(product))

          cond do
            source[:missing] ->
              {product, :missing, :missing}

            source[:here] == false ->
              {product, :elsewhere, :elsewhere}

            true ->
              case fetch(source, checkout, root) do
                :ok -> {product, :ok, named_deps(checkout)}
                {:error, _} = error -> {product, error, :unchecked}
              end
          end
        end,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, result} -> result end)

    fetched = Map.new(reads, fn {product, fetch, _deps} -> {product, fetch} end)
    {refusal(removed, Enum.map(reads, fn {product, _, deps} -> {product, deps} end)), fetched}
  end

  defp refusal(removed, read) do
    for {product, :unchecked} <- read,
        do: Mix.shell().info([:yellow, "canary: #{product}: unchecked, could not fetch it"])

    for {product, :elsewhere} <- read,
        do: Mix.shell().info("canary: #{product}: unchecked, not on this host")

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

  # The packages a file of which the pushed range changed and whose CHANGELOG.md
  # gained no line under `### Breaking` (`testing/FR-1044`, `testing/FR-1066`).
  defp missing_breaking(root, base) do
    with true <- is_binary(base),
         {out, 0} <-
           System.cmd("git", ["diff", "--name-only", base, "HEAD", "--", "packages"], cd: root) do
      paths = String.split(out, "\n", trim: true)

      for dir <- root |> package_files("HEAD") |> Enum.map(&Path.dirname/1),
          shipped = shipped(root, dir),
          Enum.any?(paths, &shipped?(&1, dir, shipped)),
          not breaking_added?(root, base, dir),
          do: Path.basename(dir)
    else
      _ -> []
    end
  end

  defp shipped?(path, dir, shipped),
    do:
      Enum.any?(shipped, &(path == "#{dir}/#{&1}" or String.starts_with?(path, "#{dir}/#{&1}/")))

  defp shipped(root, dir) do
    declared =
      with {:ok, text} <- File.read(Path.join([root, dir, "mix.exs"])),
           {:ok, ast} <- Code.string_to_quoted(text),
           {_, [files | _]} <- Macro.prewalk(ast, [], &package_files_entry/2) do
        files
      else
        _ -> nil
      end

    case declared do
      nil -> ~w(lib priv config mix.exs)
      files -> Enum.reject(files, &String.match?(&1, ~r/^(README|LICENSE|CHANGELOG)/i))
    end
  end

  defp package_files_entry({:package, body} = node, acc), do: {node, files_in(body, acc)}

  defp package_files_entry({kind, _, [{:package, _, _}, body]} = node, acc)
       when kind in [:def, :defp],
       do: {node, files_in(body, acc)}

  defp package_files_entry(node, acc), do: {node, acc}

  defp files_in(body, acc) do
    body
    |> Macro.prewalk(acc, fn
      {:files, {:sigil_w, _, [{:<<>>, _, [words]}, _]}} = pair, found when is_binary(words) ->
        {pair, [String.split(words) | found]}

      {:files, list} = pair, found when is_list(list) ->
        {pair, if(Enum.all?(list, &is_binary/1), do: [list | found], else: found)}

      other, found ->
        {other, found}
    end)
    |> elem(1)
  end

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
      for {product, source} <- Enum.sort(in_push(root)),
          source[:here] != false and !source[:missing] do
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
