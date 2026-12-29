defmodule Lagrange.Hosting.MaterializedApp do
  @moduledoc """
  Running the materialized application inside its sandbox, and reading whether
  it is currently building.

  ## The build state is read from the process output

  A compile failure is the application's own code failing, so it cannot be relied
  on to write a status file; `mix`'s output comes from one layer below. A `500` is
  also what a runtime error produces, so the HTTP response cannot tell.

  The log accumulates: classification keeps the **last** of the two markers `mix`
  emits (a compile pass beginning, a compile pass failing), so fixing a file
  returns the state to `:ok`.

  ## ⚠️ `:unknown` is not `:ok`

  An unreachable sandbox, a missing log and a mechanism with no `execute/3` all
  answer `:unknown`. `studio/FR-008/S2` makes "nobody knows" a disclosure, so a
  surface must not fold it into "building".
  """
  @moduledoc tier: :public

  @typedoc """
  What the application's own output says about its last compile.

  `nil` is the fourth case and lives at the caller: an environment whose stack
  has no materialized application has no build state to report, which is
  distinct from all three of these.
  """
  @type t :: :ok | :failing | :unknown

  @typedoc """
  How far a build that has not booted yet has come.

  `fraction` is `nil` when the total is unknown. `done` and `total` count
  dependencies, `files` the application's own `Compiling N files`.
  """
  @type progress :: %{
          phase: :deps | :app | :starting,
          fraction: float() | nil,
          done: non_neg_integer(),
          total: non_neg_integer() | nil,
          files: pos_integer() | nil
        }

  require Logger

  alias Lagrange.Hosting.ApplicationEnv
  alias Lagrange.Hosting.Credentials
  alias Lagrange.Hosting.MixCommand
  alias Lagrange.Hosting.Publish.Candidate
  alias Lagrange.Hosting.StartRepair
  alias Lagrange.Hosting.Schema
  alias Lagrange.Hosting.SiteFacts
  alias Lagrange.Hosting.Slots
  alias Lagrange.Hosting.StandIn

  @workspace "/workspace"

  # ⚠️ A shell expression, not a path: a Beam sandbox has no `/tmp`, and a fixed
  # path there makes `sh` exit on the redirect, so nothing listens on the port.
  @log_path ~S|$(for d in /tmp "$HOME"; do [ -d "$d" ] && [ -w "$d" ] && { echo "$d"; break; }; done)/lagrange-app.log|

  # ⚠️ Tailwind and esbuild unpack native addons into the temporary directory;
  # without `/tmp` or `TMPDIR` the watcher dies and no CSS is served.
  @tmpdir ~S'[ -d /tmp ] && [ -w /tmp ] || { export TMPDIR="$HOME/.tmp"; mkdir -p "$TMPDIR"; }'

  @tail_lines 200

  @read_timeout_ms 10_000

  @start "start-it"
  @skip "leave-it"
  @reboot "reboot-it"
  @nothing_built "nothing-built"

  @boot_mark "_build/.lagrange-boot"

  @published_build "_build/published"

  @release "lagrange_site"
  @release_bin "_release/bin/#{@release}"
  @failed_release "_release.failed"
  @release_failed "lagrange: the release exited with status"

  @doc "The name of the release a published slot is built and started as (`sandbox/FR-289`)."
  @spec release() :: String.t()
  def release, do: @release

  @compile_failed "== Compilation error in file"
  # A recompile of an already-failed file prints the exception alone, before any
  # `Generated` line.
  @compile_raised "** ("
  @compile_started "Compiling "
  @compile_done "Generated "
  @booted "Endpoint at http"

  @locked_tag "lagrange-locked "
  @app_tag "lagrange-app "
  @mark_tag "lagrange-mark "
  @deps_share 0.8
  @app_at 0.85
  @starting_at 0.95

  @doc """
  Where the application's output is collected inside the sandbox, as a shell
  expression to interpolate into a `sh -c` script, unquoted.
  """
  @spec log_path() :: String.t()
  def log_path, do: @log_path

  @doc "The script line that gives the application a writable temporary directory."
  @spec tmpdir() :: String.t()
  def tmpdir, do: @tmpdir

  @doc """
  Starts the materialized application, collecting its output at `log_path/0`.

  Returns as soon as the server is *launched*, not when it is serving: a cold
  `mix deps.get` and compile take minutes, and a caller that blocked on them
  would hold whatever it is holding -- a LiveView's mount, an approval's
  transaction -- for that long. The build state and the sandbox's own address
  are how a surface finds out it is up.

  The log is truncated first, so `build_state/1` reads this run rather than
  the accumulated output of every run before it.

  A workspace whose open merge still holds a conflict marker is not started:
  slot `"a"` runs the last good commit instead (`sandbox/FR-1593`).
  """
  @spec start(struct()) :: :ok | {:error, term()}
  def start(record) do
    case stand_in(record) do
      :ok ->
        start(record, "a")

      :none ->
        start_root(record)

      {:error, reason} ->
        Logger.warning("sandbox #{record.id}: no version could stand in: #{inspect(reason)}")
        start_root(record)
    end
  end

  defp stand_in(%{workspace_path: root} = record) when is_binary(root) do
    if Slots.serving(root) == :root and StandIn.held(root) != [] do
      with {:ok, sha} <- StandIn.commit(record, root),
           {:ok, _sha} <- Slots.checkout(root, "a", sha),
           :ok <- Candidate.seed(record, :reload, :root, "a"),
           :ok <- Slots.stand(root, sha),
           do: SiteFacts.changed(record)
    else
      :none
    end
  end

  defp stand_in(_record), do: :none

  defp end_stand_in(%{workspace_path: root} = record) when is_binary(root),
    do: if(Slots.standing(root), do: stop(record, "a"), else: :ok)

  defp end_stand_in(_record), do: :ok

  defp start_root(record) do
    with :ok <- end_stand_in(record), do: launch_root(record)
  end

  defp launch_root(record) do
    # ⚠️ A generated backend reads its credential with `System.fetch_env!/1`
    # and, without it, raises at boot in a container that is running,
    # reachable, and answering nothing.
    :ok = Credentials.ensure(record)

    script = start_script(@workspace, migrate: StartRepair.migrate(record))

    case Lagrange.Hosting.execute_in_sandbox(record, {"sh", ["-c", script]}, timeout: 600_000) do
      {:ok, %{exit_status: 0}} ->
        :ok

      {:ok, %{exit_status: status} = done} ->
        {:error, Lagrange.Hosting.EnvFile.would_not_start(status, done[:stderr])}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Stops the root's server, if one runs, and starts it on the code the
  workspace now holds.

  `start/1` beside a running server launches a second one, which truncates the
  log `build_state/1` reads, then dies on the taken port and leaves the old
  server answering on the old code.
  """
  @spec restart(struct()) :: :ok | {:error, term()}
  def restart(record) do
    with :ok <- stop(record, :root), do: start(record)
  end

  @doc """
  Starts the application in `slot`, on that slot's port.

  `:root` is `start/1`. A named slot runs `launcher/0` instead of
  `mix phx.server`, so the port comes from `PORT` whatever the application's
  own config says, and the process carries `lagrange-slot=<slot>` in its argv,
  which is how `stop/2` finds this one instance and not its neighbour.
  """
  @spec start(struct(), Slots.serving()) :: :ok | {:error, term()}
  def start(record, :root), do: start(record)

  def start(record, slot) do
    :ok = Credentials.ensure(record)

    script =
      slot_script(slot, Slots.port(slot, record.service_port),
        migrate: StartRepair.migrate(record)
      )

    case Lagrange.Hosting.execute_in_sandbox(record, {"sh", ["-c", script]}, timeout: 600_000) do
      {:ok, %{exit_status: 0}} ->
        :ok

      {:ok, %{exit_status: status} = done} ->
        {:error, Lagrange.Hosting.EnvFile.would_not_start(status, done[:stderr])}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Stops the application in `slot`, and only that one, waiting up to ten
  seconds for it to exit so the port is free for whatever starts next.

  ⚠️ `:root` still matches `[p]hx.server`. A named slot never runs
  `phx.server`, so stopping the root cannot take a slot down with it. The
  root's stand-in, when one runs, is stopped with it.
  """
  @spec stop(struct(), Slots.serving()) :: :ok | {:error, term()}
  def stop(record, :root) do
    with :ok <- end_stand_in(record), do: stop_slot(record, :root)
  end

  def stop(%{workspace_path: root} = record, "a") when is_binary(root) do
    standing = Slots.standing(root)

    with :ok <- stop_slot(record, "a"),
         :ok <- Slots.unstand(root),
         do: if(standing, do: SiteFacts.changed(record), else: :ok)
  end

  def stop(record, slot), do: stop_slot(record, slot)

  defp stop_slot(record, slot) do
    case Lagrange.Hosting.execute_in_sandbox(record, {"sh", ["-c", stop_script(slot)]},
           timeout: 30_000
         ) do
      {:ok, %{exit_status: 0}} -> :ok
      {:ok, %{exit_status: status}} -> {:error, {:app_would_not_stop, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "The script `stop/2` runs."
  @spec stop_script(Slots.serving()) :: String.t()
  def stop_script(slot) do
    pattern = running_pattern(slot)

    """
    pkill -f '#{pattern}'
    for _ in $(seq 1 20); do pgrep -f '#{pattern}' >/dev/null 2>&1 || exit 0; sleep 0.5; done
    pkill -9 -f '#{pattern}'
    exit 0
    """
  end

  # The bracket keeps `pgrep -f` from matching the `sh -c` that runs it, whose
  # argv holds the pattern.
  defp running_pattern(:root), do: "[p]hx.server"

  defp running_pattern(slot) do
    {first, rest} = String.split_at(to_string(slot), 1)
    "(lagrange|axonn)-slot=[#{first}]#{rest}"
  end

  defp serving(%{workspace_path: root}) when is_binary(root), do: Slots.serving(root)
  defp serving(_record), do: :root

  @doc """
  Where `slot`'s output is collected, as `log_path/0` is for the root. Each
  slot has its own, so starting the candidate does not truncate the log of
  the version that serves.
  """
  @spec log_path(Slots.serving()) :: String.t()
  def log_path(:root), do: @log_path
  def log_path(slot), do: String.replace_suffix(@log_path, ".log", "-#{slot}.log")

  # A server started before the rename keeps writing the old log until it
  # restarts (`deployment/FR-121`).
  defp read_log(slot) do
    path = log_path(slot)
    ~s(log=#{path}; [ -f "$log" ] || log=#{String.replace(path, "/lagrange-app", "/axonn-app")})
  end

  @doc """
  The script `start/2` runs for a named slot.

  The same sourcing as `start_script/1`, from the workspace root, because the
  credential and the secrets are written there and nowhere else. A release
  that exits with an error moves aside to `#{@failed_release}` and the slot
  starts from source (`sandbox/FR-289`); one stopped by a signal does not.
  """
  @spec slot_script(Slots.slot(), pos_integer(), keyword()) :: String.t()
  def slot_script(slot, port, opts \\ []) do
    dir = Slots.dir(slot)
    migrate = Keyword.get(opts, :migrate, false)

    """
    cd #{dir} || exit 64
    log=#{log_path(slot)}
    : > "$log" || exit 66
    set -a; #{ApplicationEnv.source_optional(@workspace)}; set +a
    set -a; #{Credentials.source_optional(@workspace)}; set +a
    #{@tmpdir}
    export PORT=#{port}
    from_source() {
    #{Schema.prewarm_command()}
    #{MixCommand.command("mix deps.get")} >>"$log" 2>&1 || exit 65
    rm -rf #{@published_build}; mkdir -p #{@published_build} || exit 67
    [ ! -d _build/dev ] || cp -a _build/dev/. #{@published_build}/
    }
    launch() { MIX_BUILD_PATH=#{dir}/#{@published_build} mix run --no-compile --no-start --no-halt -e '#{launcher(slot)}'; }
    if [ -x #{@release_bin} ]; then
      (
        trap '' HUP
        #{StartRepair.migrated(migrate, @workspace, "prod")}
        RELEASE_DISTRIBUTION=none ERL_AFLAGS="-lagrange-slot=#{slot}" #{@release_bin} start
        status=$?
        if [ "$status" -ne 0 ] && [ "$status" -lt 128 ]; then
          echo "#{@release_failed} $status; starting from source"
          rm -rf #{@failed_release}; mv _release #{@failed_release}
          from_source && #{StartRepair.healed("launch")}
        fi
      ) >>"$log" 2>&1 &
    else
      from_source
      (
        trap '' HUP
        #{StartRepair.migrated(migrate, @workspace)}
        #{StartRepair.healed("launch")}
      ) >>"$log" 2>&1 &
    fi
    echo started
    """
  end

  @doc """
  The Elixir `mix run -e` evaluates to serve a slot.

  `phx.server` takes its port from the application's config, and a generated
  `dev.exs` may hard-code 4000, so both slots would bind one port. The
  launcher puts `PORT` into every endpoint's `http` config and turns serving
  on before the application starts, which is all `phx.server` does besides.

  A slot serves visitors, so the launcher also turns off what `dev.exs`
  turns on for the studio preview (debug error pages, the code reloader,
  template annotations, the inspector bridge, the reload plugs a generated
  endpoint mounts unconditionally) and recompiles the application
  into `#{@published_build}`, because the endpoint reads those at compile
  time. The `_build/dev` the publish steps compile into is left as it was.

  A slot signs sessions with the sandbox's own `LAGRANGE_SECRET_KEY_BASE`
  (`Lagrange.Hosting.Credentials.secret_key_base/1`), never the
  generated config's, and with a key of its own boot when it has no
  database.

  ⚠️ Double quotes only. It is interpolated inside single quotes in a
  `sh -c` script.
  """
  @spec launcher(Slots.slot()) :: String.t()
  def launcher(slot) do
    """
    _slot = "lagrange-slot=#{slot}"
    port = String.to_integer(System.fetch_env!("PORT"))
    app = Mix.Project.config()[:app]
    Application.load(app)
    for {key, conf} <- Application.get_all_env(app), is_atom(key), Keyword.keyword?(conf),
        String.ends_with?(Atom.to_string(key), "Endpoint") do
      http = Keyword.put(Keyword.get(conf, :http, []), :port, port)
      secret = System.get_env("LAGRANGE_SECRET_KEY_BASE") || System.get_env("AXONN_SECRET_KEY_BASE") || Base.url_encode64(:crypto.strong_rand_bytes(64), padding: false)
      published = [http: http, server: true, debug_errors: false, code_reloader: false, reloadable_apps: [], live_reload: [], watchers: [], secret_key_base: secret]
      Application.put_env(app, key, Keyword.merge(conf, published), persistent: true)
    end
    Application.put_env(app, #{inspect(Lagrange.Hosting.Schema.inspector_flag())}, false, persistent: true)
    Application.put_env(:phoenix_live_view, :debug_attributes, false, persistent: true)
    Application.put_env(:phoenix_live_view, :debug_heex_annotations, false, persistent: true)
    Application.put_env(:phoenix, :serve_endpoints, true, persistent: true)
    Mix.Task.run("compile", ["--force"])
    {:ok, _} = Application.ensure_all_started(app)
    """
    |> String.replace("\n", "; ")
    |> String.replace(~r/;\s*;/, ";")
    |> String.replace(~r/(do|,);\s*/, "\\1 ")
  end

  @doc """
  The script `start/1` runs, rooted at `workspace`.

  ⚠️ The project's application secrets are sourced **before** the platform's
  database credential, so a stored name that collides with
  one of the platform's is overwritten by the platform's value rather than
  overwriting it. Both are guarded: a project that never stored a secret has no
  file, and an unguarded `.` on an absent file fails the start.

  ⚠️ No value appears in the script. Both files are sourced, never inlined.
  """
  @spec start_script(String.t(), keyword()) :: String.t()
  def start_script(workspace \\ @workspace, opts \\ []) do
    """
    cd #{workspace} || exit 64
    log=#{@log_path}
    : > "$log" || exit 66
    set -a; #{ApplicationEnv.source_optional(workspace)}; set +a
    set -a; #{Credentials.source_optional(workspace)}; set +a
    #{@tmpdir}
    #{Schema.prewarm_command()}
    #{MixCommand.command("mix deps.get")} >>"$log" 2>&1 || exit 65
    #{boot_mark()}
    (
    trap '' HUP
    #{StartRepair.migrated(Keyword.get(opts, :migrate, false), workspace)}
    #{StartRepair.healed("mix phx.server")}
    ) >>"$log" 2>&1 &
    echo started
    """
  end

  @doc "Marks the moment the root's server boots, for `probe_script/2` to compare against."
  @spec boot_mark() :: String.t()
  def boot_mark, do: "mkdir -p _build && touch #{@boot_mark}"

  @doc """
  Starts the application if the sandbox holds one and it is not already running.

  Called on every sandbox start, because a sandbox that the idle sweep reclaimed
  and the gateway later woke comes back with its workspace and without its
  server -- and a preview pointed at an address that answers nothing is the
  handoff silently undone.

  A stand-in whose merge is resolved makes way for the workspace
  (`sandbox/FR-1593`). Otherwise three answers, and only the last does anything:

    * no `mix.exs` in the workspace — this sandbox holds no materialized
      application yet;
    * a `phx.server` already running — starting a second one would bind a port
      that is taken, and its refusal would land in the log `build_state/1`
      reads;
    * otherwise — `start/2`.

  ⚠️ `[p]hx.server`, never `phx.server`. `pgrep -f` matches this script's own
  `sh -c`, whose argv holds the pattern, so the plain spelling always found a
  server and never started one. The bracket matches `phx.server` and not
  itself.

  ⚠️ Best-effort by contract. It answers `:ok` when it cannot ask, because a
  sandbox that started is started whether or not an application inside it did,
  and failing the start transition over this would take the preview's address
  away as well as its content.
  """
  @spec ensure_started(struct()) :: :ok
  def ensure_started(record) do
    script = probe_script(StandIn.running(record))

    case Lagrange.Hosting.execute_in_sandbox(record, {"sh", ["-c", script]},
           timeout: @read_timeout_ms
         ) do
      {:ok, %{exit_status: 0, stdout: output}} -> start_if_wanted(output, record)
      _unaskable -> :ok
    end
  catch
    _kind, _reason -> :ok
  end

  defp start_if_wanted(output, record) do
    result =
      case if(StandIn.over?(record), do: :restart, else: probe_answer(output)) do
        :start -> start(record, serving(record))
        :restart -> restart(record)
        :leave -> :ok
      end

    with {:error, reason} <- result do
      Logger.warning("materialized app in #{record.id} would not start: #{inspect(reason)}")
    end

    :ok
  end

  @doc """
  The script `ensure_started/1` runs for `slot`. The root's server is
  restarted when `mix.exs`, `mix.lock` or `config/` changed after it booted.
  """
  @spec probe_script(Slots.serving(), String.t()) :: String.t()
  def probe_script(slot, dir \\ nil) do
    """
    cd #{dir || Slots.dir(slot)} 2>/dev/null && [ -f mix.exs ] || { echo #{@nothing_built}; exit 0; }
    pid=$(pgrep -o -f '#{running_pattern(slot)}' 2>/dev/null) || { echo #{@start}; exit 0; }
    #{stale(slot)}
    echo #{@skip} $(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ')
    """
  end

  defp stale(:root),
    do:
      ~s{[ -f #{@boot_mark} ] && [ -n "$(find mix.exs mix.lock config -newer #{@boot_mark} 2>/dev/null | head -n 1)" ] && \{ echo #{@reboot}; exit 0; \}}

  defp stale(_slot), do: ""

  @typedoc "What `probe/1` reads: the running process's age is in seconds."
  @type probe :: :nothing_built | :start | :restart | {:running, non_neg_integer() | nil}

  @doc """
  Runs `probe_script/2` for the slot that runs (`sandbox/FR-284`). A stand-in
  whose merge is resolved reads `:restart` (`sandbox/FR-1593`).
  """
  @spec probe(struct()) :: {:ok, probe()} | {:error, term()}
  def probe(record) do
    case Lagrange.Hosting.execute_in_sandbox(
           record,
           {"sh", ["-c", probe_script(StandIn.running(record))]},
           timeout: @read_timeout_ms
         ) do
      {:ok, %{exit_status: 0, stdout: output}} ->
        {:ok, if(StandIn.over?(record), do: :restart, else: probe_reading(output))}

      {:ok, %{exit_status: status}} ->
        {:error, {:probe_failed, status}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc false
  @spec probe_reading(String.t()) :: probe()
  def probe_reading(output) do
    cond do
      String.contains?(output, @nothing_built) -> :nothing_built
      String.contains?(output, @reboot) -> :restart
      String.contains?(output, @start) -> :start
      true -> {:running, age(output)}
    end
  end

  defp age(output) do
    case Regex.run(~r/#{@skip}\s+(\d+)/, output) do
      [_line, seconds] -> String.to_integer(seconds)
      nil -> nil
    end
  end

  @doc "Starts `record`'s application from what `probe/1` read; a running one is stopped first."
  @spec start_from(struct(), probe()) :: :ok | {:error, term()}
  def start_from(_record, :nothing_built), do: :ok
  def start_from(record, :start), do: start(record, serving(record))
  def start_from(record, :restart), do: restart(record)

  def start_from(record, {:running, _age}) do
    slot = serving(record)
    with :ok <- stop(record, slot), do: start(record, slot)
  end

  @doc false
  @spec probe_answer(String.t()) :: :start | :restart | :leave
  def probe_answer(output) do
    cond do
      String.contains?(output, @reboot) -> :restart
      String.contains?(output, @start) -> :start
      true -> :leave
    end
  end

  @doc """
  What the application's output says about its last compile.

  Never raises and never returns an error tuple: every failure to read is
  `:unknown`, because a surface has to render something and "the read failed"
  and "nobody knows" are the same thing to the person looking at it.
  """
  @spec build_state(struct()) :: t()
  def build_state(record) do
    case log_tail(record, @tail_lines) do
      nil -> :unknown
      output -> classify(output)
    end
  end

  @doc false
  @spec log_tail(struct(), pos_integer()) :: String.t() | nil
  def log_tail(record, lines) do
    command = "#{read_log(StandIn.running(record))}; tail -n #{lines} \"$log\" 2>/dev/null"

    # ⚠️ `repair: false`: this is a polled *read*, and a read that healed
    # would put a restart on a polling loop and fight
    # `Lagrange.Hosting.Workers.IdleSandboxSweepWorker` over reclaimed sandboxes.
    case Lagrange.Hosting.execute_in_sandbox(record, {"sh", ["-c", command]},
           timeout: @read_timeout_ms,
           repair: false
         ) do
      {:ok, %{exit_status: 0, stdout: output}} -> output
      _unreadable -> nil
    end
  catch
    _kind, _reason -> nil
  end

  @doc "Whether the root's server is still compiling, by the end of its log (`agents/FR-491`)."
  @spec building?(struct()) :: boolean()
  def building?(record) do
    slot = if StandIn.standing(record), do: "a", else: :root
    command = "#{read_log(slot)}; tail -n #{@tail_lines} \"$log\" 2>/dev/null"

    case Lagrange.Hosting.execute_in_sandbox(record, {"sh", ["-c", command]},
           timeout: @read_timeout_ms,
           repair: false
         ) do
      {:ok, %{exit_status: 0, stdout: output}} -> compiling?(output)
      _unreadable -> false
    end
  catch
    _kind, _reason -> false
  end

  @doc "Whether a captured log ends while mix is still compiling."
  @spec compiling?(String.t()) :: boolean()
  def compiling?(output) when is_binary(output) do
    output
    |> String.split("\n")
    |> Enum.reduce(false, fn line, compiling ->
      cond do
        String.contains?(line, [@compile_failed, "** ("]) -> false
        String.contains?(line, @booted) -> false
        String.contains?(line, @compile_started) or String.starts_with?(line, "==> ") -> true
        true -> compiling
      end
    end)
  end

  @doc """
  The build state and the build progress, from one read of `slot`'s log, its
  `mix.lock` and its `mix.exs`. Never raises: an unreadable sandbox is
  `{:unknown, nil}`, and a workspace with no `mix.exs` is `nil`.
  """
  @spec reading(struct()) :: {t(), progress() | nil} | nil
  def reading(record) do
    slot = StandIn.running(record)

    case Lagrange.Hosting.execute_in_sandbox(record, {"sh", ["-c", reading_script(slot)]},
           timeout: @read_timeout_ms,
           repair: false
         ) do
      {:ok, %{exit_status: 0, stdout: output}} -> read(output)
      _unreadable -> {:unknown, nil}
    end
  catch
    _kind, _reason -> {:unknown, nil}
  end

  defp read(output) do
    if String.contains?(output, @app_tag), do: {classify(output), progress(output)}
  end

  @doc "The script `reading/1` runs: tagged lock and app names, every build marker in the log, then its tail."
  @spec reading_script(Slots.serving()) :: String.t()
  def reading_script(slot) do
    """
    #{read_log(slot)}
    cd #{Slots.dir(slot)} 2>/dev/null && {
      sed -n 's/^  "\\([a-z0-9_]*\\)".*/#{@locked_tag}\\1/p' mix.lock 2>/dev/null
      sed -n 's/^ *app: :\\([a-z0-9_]*\\).*/#{@app_tag}\\1/p' mix.exs 2>/dev/null | head -n 1
    }
    grep -E '^(==> |Compiling |Generated )|#{@booted}|#{@compile_failed}|[*][*] [(]' "$log" 2>/dev/null | sed 's/^/#{@mark_tag}/'
    tail -n #{@tail_lines} "$log" 2>/dev/null
    exit 0
    """
  end

  @doc """
  The build progress `reading_script/1`'s output reports, or `nil` when no
  build is under way: nothing compiled yet, the endpoint booted, or the
  compile failed.

  Dependencies fill the bar to #{@deps_share}, the application's own compile
  holds it at #{@app_at} and the step from its `Generated` line to the
  endpoint at #{@starting_at}. Output with no tagged markers is read as the
  log itself.
  """
  @spec progress(String.t()) :: progress() | nil
  def progress(output) when is_binary(output) do
    lines = String.split(output, "\n")
    locked = for @locked_tag <> name <- lines, into: MapSet.new(), do: name
    app = Enum.find_value(lines, &app_name/1)

    marks =
      case for(@mark_tag <> line <- lines, do: line) do
        [] -> lines
        marks -> marks
      end

    built =
      for line <- marks, name = header(line), name not in [nil, app], into: MapSet.new(), do: name

    done = if MapSet.size(locked) > 0, do: MapSet.intersection(built, locked), else: built

    marks
    |> Enum.reduce(%{phase: nil, files: nil}, &phase(&1, &2, app))
    |> measured(MapSet.size(done), MapSet.size(locked))
  end

  defp app_name(@app_tag <> name), do: name
  defp app_name(_line), do: nil

  defp header("==> " <> name), do: String.trim(name)
  defp header(_line), do: nil

  defp phase(_line, %{phase: :done} = state, _app), do: state

  defp phase(line, state, app) do
    cond do
      String.contains?(line, [@compile_failed, "** ("]) ->
        %{state | phase: :failed}

      String.contains?(line, @booted) ->
        %{state | phase: :done}

      String.starts_with?(line, "==> ") ->
        %{state | phase: if(header(line) == app, do: :app, else: :deps)}

      match = Regex.run(~r/^Compiling (\d+) files? \(/, line) ->
        compiling(state, String.to_integer(Enum.at(match, 1)))

      String.starts_with?(line, "Generated ") and generated_app?(line, state, app) ->
        %{state | phase: :starting}

      true ->
        state
    end
  end

  defp compiling(%{phase: phase} = state, files) when phase in [nil, :app, :starting, :failed],
    do: %{state | phase: :app, files: files}

  defp compiling(state, _files), do: state

  defp generated_app?(_line, %{phase: :app}, _app), do: true
  defp generated_app?(line, _state, app), do: is_binary(app) and line == "Generated #{app} app"

  defp measured(%{phase: phase}, _done, _total) when phase in [nil, :done, :failed], do: nil

  defp measured(%{phase: :deps}, done, total) do
    fraction = if total > 0, do: @deps_share * min(done / total, 1.0)
    %{phase: :deps, fraction: fraction, done: done, total: total(total), files: nil}
  end

  defp measured(%{phase: :app, files: files}, done, total),
    do: %{phase: :app, fraction: @app_at, done: done, total: total(total), files: files}

  defp measured(%{phase: :starting, files: files}, done, total),
    do: %{phase: :starting, fraction: @starting_at, done: done, total: total(total), files: files}

  defp total(0), do: nil
  defp total(total), do: total

  @doc """
  The build state a captured log reports, exposed so it can be graded against
  recorded output rather than only against a container.
  """
  @spec classify(String.t()) :: t()
  def classify(output) when is_binary(output) do
    output
    |> String.split("\n")
    |> Enum.map(&String.replace_prefix(&1, @mark_tag, ""))
    |> Enum.reduce({:unknown, false}, fn line, {state, compiling?} ->
      cond do
        String.contains?(line, @compile_failed) -> {:failing, false}
        compiling? and String.starts_with?(line, @compile_raised) -> {:failing, false}
        String.contains?(line, @compile_started) -> {:ok, true}
        String.starts_with?(line, @compile_done) -> {state, false}
        String.contains?(line, @booted) -> {:ok, false}
        true -> {state, compiling?}
      end
    end)
    |> elem(0)
  end
end
