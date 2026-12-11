defmodule Gatehouse.Preflight do
  @moduledoc """
  The inputs a gate needs, checked in seconds before its first step
  (`testing/FR-1236`): `deps` against `mix.lock`, each tracked
  `package-lock.json` against its `node_modules`, the Playwright browser (both only for a lock whose
  directory a step of the run lists in `npm`, SCR-002),
  the test database, free disk, the `mise.toml` pins and the refs git's gc
  cannot parse (`testing/FR-1557`). The checks run side
  by side with a 2-second timeout each; one that times out is a gap, and one
  whose input the checkout does not declare is skipped. `run/1` returns
  `{:ok, line}` or `{:gaps, lines}`: the `environment:` lines naming each
  missing input and its repair command.

  Options: `root:`, `gate:`, `free:`, `database:` as `{host, port}` (else
  `preflight: [database: ...]` in `.gatehouse.exs`, `DATABASE_URL`, `PGHOST`),
  `browsers_path:`, `timeout:` in ms and `steps:`, the run's `Gatehouse.Step`s:
  with them, a lock, the browser of its package and an unlocked Playwright `package.json` are
  required only when a step lists their directory in `npm`; without them, every one is.

  Before the checks, each app (the root or `apps/*`) with an `assets/` directory whose `mix.exs`
  has an `assets.build` alias and whose `priv/static/assets` is missing or older than
  the newest file under its `assets/` gets `npm ci` when its `node_modules` is
  missing, then `mix assets.build`, with one `environment:` line per app built;
  a failed repair is a gap (`testing/FR-1412`).
  """
  @moduledoc tier: :extension

  alias Gatehouse.{Config, Disk}

  @timeout_ms 2_000
  @local_ms 10_000
  @postgres_ssl_request <<8::32, 80_877_103::32>>

  @type gap :: {input :: String.t(), fix :: String.t()}

  @doc "Runs every check; the first element tells whether any input is missing."
  @spec run(keyword()) :: {:ok, String.t()} | {:gaps, [String.t()]}
  def run(opts \\ []) do
    root = Keyword.get_lazy(opts, :root, &Config.root/0)
    timeout = Keyword.get(opts, :timeout, @timeout_ms)
    started = System.monotonic_time(:millisecond)
    {built, asset_gaps} = Gatehouse.Preflight.Assets.repair(root)

    checks = checks(root, opts)

    # ⚠️ A local check shares a loaded machine with the gate, so it gets a wider ceiling than
    # the database probe, which crosses the network.
    tasks = Enum.map(checks, fn {name, _late, fun} -> {name, Task.async(fun)} end)

    results =
      for {{name, task}, {_name, late, _fun}} <- Enum.zip(tasks, checks) do
        limit = if name == "database", do: timeout, else: max(timeout, @local_ms)

        case Task.yield(task, limit) || Task.shutdown(task, :brutal_kill) do
          {:ok, result} -> {name, result}
          _ -> {name, {:gaps, [late.(limit)]}}
        end
      end

    seconds = (System.monotonic_time(:millisecond) - started) / 1000

    case asset_gaps ++ Enum.flat_map(results, fn {_name, result} -> gaps(result) end) do
      [] -> {:ok, Enum.join(built ++ [ok_line(results, seconds)], "\n")}
      gaps -> {:gaps, built ++ gap_lines(gaps)}
    end
  end

  defp gaps({:gaps, list}), do: list
  defp gaps(_ok), do: []

  defp ok_line(results, seconds) do
    named =
      Enum.map_join(results, ", ", fn
        {name, :ok} -> name
        {name, {:skip, why}} -> "#{name} (#{why})"
      end)

    "preflight: ok in #{:erlang.float_to_binary(seconds, decimals: 1)}s - #{named}"
  end

  defp gap_lines(gaps) do
    noun = if length(gaps) == 1, do: "input", else: "inputs"

    ["environment: preflight found #{length(gaps)} missing #{noun}, no step ran"] ++
      Enum.map(gaps, fn {input, fix} -> "  #{input} - fix: #{fix}" end)
  end

  # `{name, on_timeout, fun}`: `fun` returns `:ok`, `{:skip, why}` or
  # `{:gaps, [gap]}`; `on_timeout` makes the gap of a check that did not answer.
  defp checks(root, opts) do
    [
      {"deps", &late(&1, "deps", "mix deps.get"), fn -> deps(root) end},
      {"npm", &late(&1, "node_modules", "npm ci --prefix <dir>"),
       fn -> npm(root, needed(opts[:steps])) end},
      {"browser", &late(&1, "browser cache", "npm exec playwright install chromium"),
       fn -> browser(root, opts) end},
      {"database", &late(&1, "test database#{at(target(root, opts))}", "start the test database"),
       fn -> database(root, opts) end},
      {"disk", &late(&1, "free disk", "mix gatehouse.lanes.prune --dry-run"),
       fn -> disk(root, opts) end},
      {"mise", &late(&1, "mise.toml pins", "mise install"),
       fn -> Gatehouse.Preflight.Mise.check(root) end},
      {"refs", &late(&1, "refs", "git for-each-ref --format='%(objecttype) %(refname)'"),
       fn -> refs(root) end}
    ]
  end

  defp late(ms, input, fix), do: {"#{input} did not answer within #{ms} ms", fix}

  defp at({host, port}), do: " at #{host}:#{port}"
  defp at(nil), do: ""

  ## deps

  defp deps(root) do
    case File.read(Path.join(root, "mix.lock")) do
      {:ok, text} ->
        names = Regex.scan(~r/^\s*"([a-z0-9_]+)": \{/m, text) |> Enum.map(&List.last/1)
        missing = Enum.reject(names, &File.dir?(Path.join([root, "deps", &1])))

        cond do
          names == [] -> {:skip, "mix.lock names none"}
          missing == [] -> :ok
          true -> {:gaps, [{deps_input(missing, names), "mix deps.get"}]}
        end

      {:error, _} ->
        {:skip, "no mix.lock"}
    end
  end

  defp deps_input(missing, names) do
    first = missing |> Enum.take(3) |> Enum.join(", ")

    "deps/ lacks #{length(missing)} of #{length(names)} packages in mix.lock (#{first}#{if length(missing) > 3, do: ", ..."})"
  end

  ## npm: the lock against what npm ci installed, and the browser

  defp lock_dirs(root) do
    case System.cmd("git", ["ls-files", "-z", "--", "package-lock.json", "*/package-lock.json"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        out
        |> String.split("\0", trim: true)
        |> Enum.reject(&String.contains?(&1, "node_modules/"))
        |> Enum.map(&Path.dirname/1)
        |> Enum.sort()

      _ ->
        []
    end
  end

  defp relative(dir), do: if(dir == ".", do: ".", else: dir)

  defp needed(nil), do: :all
  defp needed(steps), do: steps |> Enum.flat_map(&(Map.get(&1, :npm) || [])) |> Enum.uniq()

  # Only the locks whose directory a step of the run lists in `npm` are checked, every one when no steps are given
  # (`testing/FR-1236`, SCR-002).
  defp in_run(dirs, :all), do: dirs
  defp in_run(dirs, needed), do: Enum.filter(dirs, &(&1 in needed))

  defp npm(root, needed) do
    locked = lock_dirs(root)

    gaps =
      Enum.flat_map(in_run(locked, needed), &lock_gap(root, &1)) ++
        Gatehouse.Preflight.Unlocked.gaps(root, locked, needed)

    cond do
      gaps != [] -> {:gaps, gaps}
      in_run(locked, needed) == [] -> {:skip, "no package-lock.json for a step of the run"}
      true -> :ok
    end
  end

  defp lock_gap(root, dir) do
    lock = Path.join([root, dir, "package-lock.json"])
    installed = Path.join([root, dir, "node_modules", ".package-lock.json"])
    fix = "npm ci --prefix #{relative(dir)}"
    name = Path.join(relative(dir), "package-lock.json") |> String.replace_prefix("./", "")

    cond do
      not File.dir?(Path.join([root, dir, "node_modules"])) ->
        [{"#{Path.dirname(name)}/node_modules is missing (#{name} is not installed)", fix}]

      not File.regular?(installed) ->
        [{"#{name} has no install record in node_modules", fix}]

      true ->
        with {:ok, wanted} <- packages(lock),
             {:ok, have} <- packages(installed),
             {a, b} <- fingerprints(wanted, have),
             true <- a != b do
          [
            {"#{name} (#{short(a)}) differs from the install in node_modules (#{short(b)})", fix}
          ]
        else
          {:error, why} -> [{"#{name} cannot be compared: #{why}", fix}]
          _same -> []
        end
    end
  end

  defp short(hash), do: binary_part(hash, 0, 8)

  defp packages(path) do
    with {:ok, text} <- File.read(path),
         {:ok, %{"packages" => %{} = packages}} <- JSON.decode(text) do
      {:ok, packages}
    else
      _ -> {:error, "#{Path.basename(path)} is unreadable"}
    end
  end

  # ⚠️ Optional packages are left out of both hashes: npm skips those that do not fit the
  # platform.
  defp fingerprints(locked, have) do
    wanted = Map.reject(locked, fn {key, entry} -> key == "" or entry["optional"] == true end)
    installed = Map.delete(have, "")
    extra? = Enum.any?(Map.keys(installed), &(not Map.has_key?(locked, &1)))
    installed_hash = installed |> Map.take(Map.keys(wanted)) |> hash()

    {hash(wanted), if(extra?, do: installed_hash <> "+extra", else: installed_hash)}
  end

  defp hash(entries) do
    entries
    |> Enum.map(fn {key, entry} -> {key, entry["version"], entry["integrity"]} end)
    |> Enum.sort()
    |> :erlang.term_to_binary()
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  defp browser(root, opts) do
    needing =
      for dir <- in_run(lock_dirs(root), needed(opts[:steps])),
          file = Path.join([root, dir, "node_modules", "playwright-core", "browsers.json"]),
          File.regular?(file),
          revisions = browser_revisions(file),
          do: {dir, revisions}

    case needing do
      [] ->
        {:skip, "no Playwright package installed"}

      list ->
        cache = browsers_path(root, list, opts)

        case Enum.reject(list, fn {_dir, revisions} -> installed?(cache, revisions) end) do
          [] ->
            :ok

          missing ->
            {:gaps,
             for {dir, revisions} <- missing do
               {wanted, command} = repair(revisions)

               {"Playwright browser #{wanted} is not in #{cache}",
                "npm exec --prefix #{relative(dir)} -- playwright install #{command}"}
             end}
        end
    end
  end

  # The headless shell the host role installs (deployment/FR-358) or the full chromium.
  # ⚠️ Either serves: a headless Playwright run uses the headless shell.
  defp installed?(cache, revisions) do
    Enum.any?(candidates(revisions), fn {name, _command} -> File.dir?(Path.join(cache, name)) end)
  end

  defp repair(revisions) do
    {name, command} = revisions |> candidates() |> List.first()
    {name, command}
  end

  defp candidates(%{shell: shell, chromium: chromium}) do
    shell_dir =
      if shell, do: [{"chromium_headless_shell-#{shell}", "chromium-headless-shell"}], else: []

    chromium_dir = if chromium, do: [{"chromium-#{chromium}", "chromium"}], else: []
    shell_dir ++ chromium_dir
  end

  defp browser_revisions(file) do
    with {:ok, text} <- File.read(file),
         {:ok, %{"browsers" => browsers}} <- JSON.decode(text) do
      revisions = %{
        shell: revision_of(browsers, "chromium-headless-shell"),
        chromium: revision_of(browsers, "chromium")
      }

      if revisions.shell || revisions.chromium, do: revisions
    else
      _ -> nil
    end
  end

  defp revision_of(browsers, name) do
    case Enum.find(browsers, &(&1["name"] == name)) do
      %{"revision" => revision} -> to_string(revision)
      _ -> nil
    end
  end

  defp browsers_path(root, [{dir, _} | _], opts) do
    case Keyword.get(opts, :browsers_path) || System.get_env("PLAYWRIGHT_BROWSERS_PATH") do
      "0" -> Path.join([root, dir, "node_modules", "playwright-core", ".local-browsers"])
      path when is_binary(path) and path != "" -> path
      _ -> default_cache()
    end
  end

  defp default_cache do
    case :os.type() do
      {:unix, :darwin} -> Path.expand("~/Library/Caches/ms-playwright")
      _ -> Path.join(System.get_env("XDG_CACHE_HOME") || Path.expand("~/.cache"), "ms-playwright")
    end
  end

  ## database

  defp database(root, opts) do
    case target(root, opts) do
      nil ->
        {:skip, "no database declared"}

      {host, port} ->
        case probe(host, port) do
          :ok ->
            :ok

          {:error, why} ->
            {:gaps,
             [
               {"test database at #{host}:#{port} does not answer (#{why})",
                "start the database at #{host}:#{port}"}
             ]}
        end
    end
  end

  defp target(root, opts) do
    section = root |> section() |> Keyword.get(:database)

    cond do
      db = Keyword.get(opts, :database) -> db
      section -> section
      url = System.get_env("DATABASE_URL") -> from_url(url)
      host = System.get_env("PGHOST") -> {host, port(System.get_env("PGPORT"))}
      true -> nil
    end
  end

  defp section(root) do
    case Config.read(root)[:preflight] do
      list when is_list(list) -> list
      _ -> []
    end
  rescue
    _ -> []
  end

  defp from_url(url) do
    case URI.parse(url) do
      %URI{host: host, port: port} when is_binary(host) -> {host, port || 5432}
      _ -> nil
    end
  end

  defp port(nil), do: 5432

  defp port(text) do
    case Integer.parse(text) do
      {port, ""} -> port
      _ -> 5432
    end
  end

  # ⚠️ The server answers an SSL request with one byte, whatever its configuration.
  defp probe(host, port) do
    case :gen_tcp.connect(String.to_charlist(host), port, [:binary, active: false], 1_500) do
      {:ok, socket} ->
        try do
          with :ok <- :gen_tcp.send(socket, @postgres_ssl_request),
               {:ok, <<answer>>} when answer in [?S, ?N] <- :gen_tcp.recv(socket, 1, 1_000) do
            :ok
          else
            {:error, reason} -> {:error, "no PostgreSQL reply: #{inspect(reason)}"}
            _other -> {:error, "not a PostgreSQL server"}
          end
        after
          :gen_tcp.close(socket)
        end

      {:error, reason} ->
        {:error, inspect(reason)}
    end
  end

  ## disk

  defp disk(root, opts) do
    gate = Keyword.get(opts, :gate, :prepush)

    case Disk.status(gate, Keyword.take(opts, [:free]) ++ [root: root]) do
      {:environment, :disk, line} ->
        {:gaps,
         [
           {String.replace_prefix(line, "environment: ", ""),
            "mix gatehouse.lanes.prune --dry-run"}
         ]}

      _ok_or_unreadable ->
        :ok
    end
  end

  ## refs

  @mirror_only ["refs/claims/", "refs/ids/"]

  # A branch or remote ref on a blob or a tree, or any ref of a namespace
  # that lives on the mirror only. A tag may name a blob, so tags are not read.
  defp refs(root) do
    if Keyword.get(section(root), :refs, true) == false do
      {:skip, "preflight: [refs: false] in .gatehouse.exs"}
    else
      case System.cmd("git", ["for-each-ref", "--format=%(objecttype) %(refname)"],
             cd: root,
             stderr_to_stdout: true
           ) do
        {out, 0} ->
          all =
            for line <- String.split(out, "\n", trim: true),
                [type, ref] = String.split(line, " ", parts: 2),
                do: {type, ref}

          {stray, kept} = Enum.split_with(all, fn {type, ref} -> stray?(type, ref) end)

          case Enum.map(stray, &elem(&1, 1)) do
            [] -> :ok
            refs -> {:gaps, [{refs_input(refs), refs_fix(refs, Enum.map(kept, &elem(&1, 1)))}]}
          end

        _ ->
          {:skip, "not a git checkout"}
      end
    end
  end

  defp stray?(type, ref) do
    String.starts_with?(ref, @mirror_only) or
      (String.starts_with?(ref, ["refs/heads/", "refs/remotes/"]) and type in ["blob", "tree"])
  end

  defp refs_input(refs) do
    first = refs |> Enum.take(3) |> Enum.join(", ")

    "#{length(refs)} stray refs point at blobs or trees (#{first}#{if length(refs) > 3, do: ", ..."})"
  end

  # Each stray ref's folder, unless a ref that is not stray shares it; then the ref alone.
  defp refs_fix(refs, kept) do
    prefixes =
      refs
      |> Enum.map(fn ref ->
        dir = Path.dirname(ref)
        if Enum.any?(kept, &String.starts_with?(&1, dir <> "/")), do: ref, else: dir
      end)
      |> Enum.uniq()

    "git for-each-ref --format='delete %(refname)' #{Enum.join(prefixes, " ")} | git update-ref --stdin"
  end
end
