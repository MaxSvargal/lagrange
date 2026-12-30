defmodule Lagrange.Loop.Agent.Cli do
  @moduledoc """
  The coder through the agent CLI on the loop's machine (`coding-loop/FR-007`):
  `claude -p --output-format stream-json` in the worktree with the
  product's project settings (`--setting-sources project`), the loop's
  settings layer beside them (`--settings`), one fixed system prompt per
  role, the closing note's schema (`--json-schema`), and
  `GATEHOUSE_ACTOR=agent` and `GATEHOUSE_LOOP` in its environment. The
  prompt goes on stdin. Option `:executable` names the CLI (default `claude`);
  a first program `locate/2` does not find ends the turn as `missing/1`
  (`coding-loop/FR-250`). Option `:home` names the account's home `locate/2`
  looks under (default the user's home).
  Option `:silent_ms` (default 30 minutes, `nil` for none) is how long the
  CLI may write no line before the turn stops it and returns
  `{:error, {:agent_silent, minutes, tail}}`. A turn that ended before any
  tool call on an API it could not reach is `{:error, {:no_egress, text}}`
  (`Stream.no_egress/1`, `coding-loop/FR-2135`).
  A request with `:as` runs the CLI as that Unix user through
  `sudo -n lagrange-as` (`coding-loop/FR-240`), in the worktree with umask
  0002, that user's own container engine and git trusting the owner's
  repositories; option `:sudo` names sudo. When the CLI ends, the script gives
  every path that user owns in the worktree the worktree's group and group
  read, write and search (`coding-loop/FR-514`), forwarding a stop to the CLI
  while it runs. Its Mix builds go to
  `_build/as-USER` of the worktree (`MIX_BUILD_ROOT`), copied from the
  worktree's `_build/dev` and `_build/test`: a build tree another account
  owns fails a compile with "not owner" (`deployment/FR-494`). The copy is
  made again when `mix.lock` differs from the one it was made with, or when
  an earlier copy did not finish, so no build of another lock stays, and when
  it holds a path another account owns, as a root cloned from another
  worktree does; a path the copy cannot replace is named on stderr
  (`deployment/FR-9345`). Before each turn every link of the root that
  resolves to nothing is pointed at what the worktree's own link names, a
  root kept from an earlier turn or made by another tool included
  (`coding-loop/FR-10191`), so a `priv` link still resolves one directory deeper, and the turn gets the
  loop's `LAGRANGE_LOOP_HOST` (option `:loop_host`), which sudo drops
  (`coding-loop/FR-10151`).
  `deps/` is the pool's one tree, read and written in place through the
  worktree's group: the turn copies none of it (`coding-loop/FR-1979`) but
  the file Phoenix's compile copies over with its mode, which it makes its
  own before the turn and, through a `mix` first on its `PATH` under the
  build root, before each `mix` it runs (`coding-loop/FR-10457`).
  """
  @moduledoc tier: :internal

  @behaviour Lagrange.Loop.Agent

  @lagrange_as "/usr/local/bin/lagrange-as"
  @as_user ~S"""
  cd "$1" || exit 1
  shift
  umask 002
  DOCKER_HOST=unix:///run/user/$(id -u)/docker.sock
  export DOCKER_HOST
  MIX_BUILD_ROOT="$PWD/_build/as-$(id -un)"
  export MIX_BUILD_ROOT
  for e in dev test; do
    seed="$MIX_BUILD_ROOT/.seeded-$e"
    [ -d "_build/$e" ] || continue
    [ -d "$MIX_BUILD_ROOT/$e" ] && { [ ! -f mix.lock ] || cmp -s mix.lock "$seed"; } &&
      [ -z "$(find "$MIX_BUILD_ROOT/$e" ! -user "$(id -u)" -print 2>/dev/null | head -n 1)" ] || {
      rm -rf "$MIX_BUILD_ROOT/$e" "$seed" "$MIX_BUILD_ROOT/.copy-$e" &&
        mkdir -p "$MIX_BUILD_ROOT/.copy-$e" &&
        cp -R "_build/$e" "$MIX_BUILD_ROOT/.copy-$e/" &&
        mv "$MIX_BUILD_ROOT/.copy-$e/$e" "$MIX_BUILD_ROOT/$e" &&
        rmdir "$MIX_BUILD_ROOT/.copy-$e" &&
        cp mix.lock "$seed"
    } 2>/dev/null
    find "$MIX_BUILD_ROOT/$e" -type l 2>/dev/null | while read -r l; do
      [ -e "$l" ] && continue
      o="_build/${l#"$MIX_BUILD_ROOT/"}"
      t=$(readlink "$o") || continue
      case $t in /*) [ ! -e "$t" ] || ln -sfn "$t" "$l" 2>/dev/null ;; *) ln -sfn "$PWD/${o%/*}/$t" "$l" 2>/dev/null ;; esac
    done
    f=$(find "$MIX_BUILD_ROOT/$e" ! -user "$(id -u)" -print 2>/dev/null | head -n 1)
    [ -z "$f" ] ||
      echo "build root: $f is another account's and could not be replaced; Mix fails on it with \"not owner\"" >&2
  done
  own='t="${MIX_DEPS_PATH:-deps}/phoenix/priv/templates/phx.gen.live/core_components.ex.eex"
  [ ! -f "$t" ] || [ -n "$(find "$t" -user "$(id -u)" 2>/dev/null)" ] ||
    { cp "$t" "$t.own-$$" && mv -f "$t.own-$$" "$t"; } 2>/dev/null ||
    { rm -f "$t.own-$$"; echo "deps: $t is another account'"'"'s and could not be replaced; Phoenix'"'"'s compile fails on it with \"not owner\"" >&2; }'
  eval "$own"
  m=$(command -v mix) && case $m in "$MIX_BUILD_ROOT"/*) false ;; esac &&
    mkdir -p "$MIX_BUILD_ROOT/bin" &&
    printf '#!/bin/sh\n%s\nexec "%s" "$@"\n' "$own" "$m" > "$MIX_BUILD_ROOT/bin/mix" &&
    chmod 755 "$MIX_BUILD_ROOT/bin/mix" && PATH="$MIX_BUILD_ROOT/bin:$PATH" && export PATH
  stamp=$(mktemp) || stamp=
  exec 3<&0
  "$@" <&3 3<&- &
  c=$!
  trap 'kill -TERM "$c" 2>/dev/null' HUP INT TERM
  s=0
  while kill -0 "$c" 2>/dev/null; do
    wait "$c"
    s=$?
  done
  g=$(stat -c %G . 2>/dev/null || stat -f %Sg .)
  me=$(id -u)
  u=$(id -un)
  # Only what this command created or changed (ctime after the stamp) and is not yet shared: a pass over every
  # file of the slot after each command, with a chgrp and chmod of each, saturated the loop host's disk (2026-12-20).
  # Other accounts' build roots are skipped: none of their entries is this account's.
  set -- . \( -path "./_build/as-*" ! -path "./_build/as-$u" ! -path "./_build/as-$u/*" -prune \) -o \
    -user "$me" ! -type l ${stamp:+-cnewer "$stamp"} \( ! -group "$g" -o ! -perm -g=rw \)
  find "$@" -exec chgrp "$g" {} + -exec chmod g+rwX {} + 2>/dev/null
  find "$@" -print 2>/dev/null |
    sed "s|^|pool files: kept its mode: |" >&2
  [ -z "$stamp" ] || rm -f "$stamp"
  exit $s
  """
  @turn_wrapper ~S"""
  "$0" "$@" < "$LAGRANGE_LOOP_PROMPT"
  s=$?
  trap '' TERM
  kill -TERM 0 2>/dev/null
  exit $s
  """
  @egress_probe ~S"""
  [ -n "$url" ] || exit 0
  url="${ANTHROPIC_BASE_URL:-$url}"
  out=$(curl -sS --max-time 10 -w '\nHTTP %{http_code}' "$url" 2>&1)
  case "$out" in
    *"HTTP 000"|*"HTTP 403") printf '%s from %s' "$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-400)" "$url"; exit 5 ;;
  esac
  exit 0
  """
  @as_check ~S"""
            url="$1"
            shift
            "$@" < /dev/null > /dev/null 2>&1
            case $? in 0) ;; 1) exit 3 ;; *) exit 4 ;; esac
            """ <> @egress_probe
  @own_probe ~S"""
             url="$1"
             """ <> @egress_probe
  @api "https://api.anthropic.com"
  @no_egress "no egress to the agent's API: "

  @share ~S"""
  s="$2/$1"
  l="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/$1"
  if [ "$3" = before ]; then
    mkdir -p -m 2770 "$s" || exit 0
    mkdir -p "${l%/*}"
    if [ -d "$l" ] && [ ! -L "$l" ]; then
      for e in "$l"/* "$l"/.[!.]*; do
        [ -e "$e" ] && [ ! -e "$s/${e##*/}" ] && mv "$e" "$s/"
      done
      rmdir "$l" 2>/dev/null || echo "left: $l holds entries $s already has"
    fi
    [ -e "$l" ] || [ -L "$l" ] || ln -s "$s" "$l"
    if [ -n "$4" ] && [ ! -e "$s/$4.jsonl" ]; then
      for f in "$2"/*/"$4.jsonl"; do
        [ -f "$f" ] && cp -p "$f" "$s/" && break
      done
    fi
  fi
  [ -L "$l" ] && chmod -R g+rwX "$s" 2>/dev/null
  exit 0
  """

  @trust [
    {"GIT_CONFIG_COUNT", "1"},
    {"GIT_CONFIG_KEY_0", "safe.directory"},
    {"GIT_CONFIG_VALUE_0", "*"}
  ]

  @silent_ms 30 * 60_000
  @turn_ms 6 * 60 * 60_000

  @not_signed_in "agent CLI not signed in: export CLAUDE_CODE_OAUTH_TOKEN (claude setup-token)"

  alias Lagrange.Loop.Agent.Stream
  alias Lagrange.Loop.VmSchedulers

  require Logger

  # model-access/FR-075, FR-076, design D2: the `claude_cli` kind's declaration.
  @contract %{
    turn: "claude -p --output-format stream-json --json-schema in the worktree",
    tools: "--tools with the role's tool list",
    mcp: "--strict-mcp-config with no --mcp-config: no MCP server starts",
    guards: "--setting-sources project: the product's hooks run",
    limits: "rejected rate_limit_event, else the result's limit line (model-access/FR-066)",
    usage: :per_model,
    skill: ".claude/skills/<name>/ in the worktree"
  }

  @usage_classes [
    input: "inputTokens",
    output: "outputTokens",
    cache_read: "cacheReadInputTokens",
    cache_creation: "cacheCreationInputTokens"
  ]
  @result_classes [
    input: "input_tokens",
    output: "output_tokens",
    cache_read: "cache_read_input_tokens",
    cache_creation: "cache_creation_input_tokens"
  ]

  @impl true
  def kind, do: :claude_cli

  @impl true
  def contract, do: @contract

  @doc "The CLI versions of the recorded fixtures under `test/fixtures/loop/kinds/claude_cli`."
  @impl true
  def versions, do: ["2.1.280"]

  @doc """
  The turn's usage per model (`model-access/FR-076`): the result's
  `modelUsage`, else its `usage` attributed to the session's model, else
  `:not_reported`. A class the CLI did not report is left out, never zero.
  """
  @impl true
  def usage(events) do
    result = Stream.result(events) || %{}

    case result do
      %{"modelUsage" => %{} = per_model} when map_size(per_model) > 0 ->
        Map.new(per_model, fn {model, u} -> {model, classes(u, @usage_classes)} end)

      %{"usage" => %{} = u} when map_size(u) > 0 ->
        model = Enum.find_value(events, &(&1["subtype"] == "init" && &1["model"])) || "unknown"
        %{model => classes(u, @result_classes)}

      _ ->
        :not_reported
    end
  end

  defp classes(u, keys) when is_map(u),
    do: for({class, key} <- keys, is_integer(u[key]), into: %{}, do: {class, u[key]})

  defp classes(_u, _keys), do: %{}

  @impl true
  def turn(request, opts \\ []) do
    executable = Keyword.get(opts, :executable, "claude")
    session = request.resume || uuid()
    [program | argv] = command(request, executable, session, opts)

    case locate(program, home(opts)) do
      nil ->
        {:error, missing(program)}

      path ->
        share(request, opts, "before")

        try do
          start(request, session, [path | argv], opts)
        after
          share(request, opts, "after")
        end
    end
  end

  # coding-loop/FR-1911 (let-any-account-continue-any-session): a turn with a
  # `:sessions` store keeps its cwd's project directory there. Before the turn,
  # as the turn's own uid, the store's directory is made and the account's
  # `projects/<slug>` links to it; a real one is moved in, which is safe then
  # because the run starts its only turn in that cwd. A resumed session the
  # store keeps under another cwd (an answer delivered in another slot) is
  # copied in first. Before and after, the CLI's 0600 files are opened to the
  # loop group.
  defp share(%{sessions: store} = request, opts, phase) when is_binary(store) do
    args = ["sh", "-c", @share, "sh", slug(request.cwd), store, phase, request.resume || ""]

    argv =
      case Map.get(request, :as) do
        nil -> tl(args)
        user -> ["-c", ~s(exec "$0" "$@"), sudo(opts), "-n", @lagrange_as, user | args]
      end

    env = [{"HOME", home(opts)} | Enum.map(request.env, fn {k, v} -> {k, v || nil} end)]

    {out, _} =
      Lagrange.Loop.Spawn.cmd("sh", argv, env: env, stderr_to_stdout: true, deadline: 60_000)

    for "left: " <> _ = line <- String.split(out, "\n"), do: Logger.warning(line)
    :ok
  end

  defp share(_request, _opts, _phase), do: :ok

  @doc "The agent CLI's project directory name for `cwd`."
  @spec slug(Path.t()) :: String.t()
  def slug(cwd), do: String.replace(cwd, ~r/[^a-zA-Z0-9]/, "-")

  defp sudo(opts), do: Keyword.get(opts, :sudo, "sudo")

  @doc """
  The path of `program`: the first executable of that name on `PATH`, else
  the one in `home`'s `.local/bin`, where the agent CLI's installer puts it
  and where a non-login shell's `PATH` does not reach; nil when neither holds
  it. A `program` that names a path is only checked.
  """
  @spec locate(String.t(), Path.t() | nil) :: Path.t() | nil
  def locate(program, home) do
    System.find_executable(program) || local_bin(program, home)
  end

  defp local_bin(program, home) when is_binary(home) do
    if not String.contains?(program, "/") do
      dir = Path.join([home, ".local", "bin"])

      case :os.find_executable(String.to_charlist(program), String.to_charlist(dir)) do
        false -> nil
        found -> List.to_string(found)
      end
    end
  end

  defp local_bin(_program, _home), do: nil

  defp home(opts), do: Keyword.get_lazy(opts, :home, &System.user_home/0)

  defp start(request, session, command, opts) do
    Gatehouse.TempPath.with_path("loop-prompt", fn prompt_file ->
      File.write!(prompt_file, request.prompt)
      started = System.monotonic_time(:millisecond)

      port =
        Lagrange.Loop.Spawn.open(
          "sh",
          # coding-loop/FR-185/S6 (design D6): no harness process outlives its
          # turn; what the CLI left running in the turn's group is stopped.
          ["-c", @turn_wrapper | command],
          deadline: @turn_ms,
          cd: request.cwd,
          env: env(request, prompt_file, opts),
          port: [:binary, :exit_status, {:line, 4_194_304}]
        )

      {events, status, halted} =
        collect(
          port,
          {request.on_call, Map.get(request, :on_event, &Function.identity/1),
           Keyword.get(opts, :silent_ms, @silent_ms)},
          [],
          "",
          false
        )

      result = Stream.result(events) || %{}

      turn = %{
        session_id: Stream.session_id(events) || session,
        text: result["result"] || "",
        note: result["structured_output"],
        events: events,
        wall_ms: System.monotonic_time(:millisecond) - started,
        halted: halted
      }

      cond do
        status == :silent -> {:error, {:agent_silent, silent_minutes(opts), tail(events)}}
        Stream.not_signed_in?(events) -> {:error, @not_signed_in}
        text = Stream.no_egress(events) -> {:error, {:no_egress, text}}
        halted or result != %{} or Stream.active?(events) -> {:ok, turn}
        true -> {:error, {:agent_exit, status, tail(events)}}
      end
    end)
  end

  @doc """
  The sign-in of the CLI option `:executable` names, read from `auth status
  --json` with no stdin (`coding-loop/FR-474`): `:unknown` when its answer
  holds no `loggedIn`. `:env` is the checked account's environment, as a
  turn gets it (`coding-loop/FR-471`).

  With `:as` the check runs as that Unix user through `sudo -n lagrange-as`,
  as the user's turn runs, and reads only the CLI's exit status: 0 is `:ok`,
  1 is not signed in, and any other status, a refused sudo among them, is
  `:unknown` (`coding-loop/FR-1893`).

  A signed-in account then proves its egress (`coding-loop/FR-2136`): `curl`
  of the option `:egress` (default the agent's API, `ANTHROPIC_BASE_URL`
  when the environment sets it; `false` for none) in the same environment
  and as the same user. No connection or an HTTP 403 is `{:error,
  no_egress(detail)}`; any other answer, a 401 among them, is the API
  reached.
  """
  @impl true
  def auth_status(opts \\ []) do
    executable = Keyword.get(opts, :executable, "claude")

    case Keyword.get(opts, :as) do
      nil -> own_auth_status(executable, opts)
      user -> user_auth_status(user, executable, opts)
    end
  end

  defp egress_url(opts), do: Keyword.get(opts, :egress, @api) || ""

  defp user_auth_status(user, executable, opts) do
    unset = for {k, false} <- Keyword.get(opts, :env, []), do: ["-u", k]

    argv =
      [sudo(opts), "-n", @lagrange_as, user, "sh", "-c", @as_check, "sh", egress_url(opts)] ++
        ["env" | List.flatten(unset)] ++ [executable, "auth", "status", "--json"]

    {out, status} =
      Lagrange.Loop.Spawn.cmd("sh", ["-c", ~s(exec "$0" "$@" < /dev/null 2> /dev/null) | argv],
        deadline: 60_000
      )

    case status do
      0 -> :ok
      3 -> {:error, @not_signed_in}
      5 -> {:error, no_egress(out)}
      _ -> :unknown
    end
  end

  @doc "Whether the agent's API answers this account; options as `auth_status/1` (`coding-loop/FR-2136`)."
  @spec egress(keyword()) :: :ok | {:error, String.t()}
  def egress(opts \\ []) do
    env = Enum.map(Keyword.get(opts, :env, []), fn {k, v} -> {k, v || nil} end)

    case Lagrange.Loop.Spawn.cmd("sh", ["-c", @own_probe, "sh", egress_url(opts)],
           env: env,
           deadline: 60_000
         ) do
      {_out, 0} -> :ok
      {out, _status} -> {:error, no_egress(out)}
    end
  end

  @doc "The harness fault of an account or a turn that reached no API, with `detail`."
  @spec no_egress(String.t()) :: String.t()
  def no_egress(detail), do: @no_egress <> String.trim(detail)

  @doc "Whether `reason` is a `no_egress/1` fault."
  @spec no_egress?(term()) :: boolean()
  def no_egress?(reason), do: is_binary(reason) and String.starts_with?(reason, @no_egress)

  defp own_auth_status(executable, opts) do
    with path when is_binary(path) <- locate(executable, home(opts)),
         {out, _status} <-
           Lagrange.Loop.Spawn.cmd(
             "sh",
             [
               "-c",
               ~s(exec "$0" "$@" < /dev/null 2> /dev/null),
               path,
               "auth",
               "status",
               "--json"
             ],
             env: Enum.map(Keyword.get(opts, :env, []), fn {k, v} -> {k, v || nil} end),
             deadline: 60_000
           ),
         {:ok, %{"loggedIn" => logged_in}} <- JSON.decode(out) do
      if logged_in == true, do: egress(opts), else: {:error, @not_signed_in}
    else
      nil -> {:error, missing(executable)}
      _ -> :unknown
    end
  end

  @doc "The harness fault a turn returns when the agent CLI is not signed in."
  @spec not_signed_in() :: String.t()
  def not_signed_in, do: @not_signed_in

  @doc "The harness fault a turn returns when `locate/2` does not find `program`."
  @spec missing(String.t()) :: String.t()
  def missing(program),
    do:
      "agent CLI not found: #{program} is not an executable on PATH nor in ~/.local/bin; " <>
        "pass --agent-cli PATH or run from a login shell"

  @doc "The argv of one turn, the prompt aside: the same for every session of a role but for the session flag."
  @spec args(Lagrange.Loop.Agent.request(), String.t()) :: [String.t()]
  def args(request, session) do
    model = request.model

    ["-p", "--output-format", "stream-json", "--verbose", "--setting-sources", "project"] ++
      [
        "--permission-mode",
        "bypassPermissions",
        "--strict-mcp-config",
        "--exclude-dynamic-system-prompt-sections"
      ] ++
      ["--append-system-prompt", request.system, "--settings", request.settings] ++
      ["--json-schema", JSON.encode!(request.schema), "--model", model[:model]] ++
      optional("--effort", model[:effort]) ++
      optional("--max-turns", model[:max_turns]) ++
      optional("--max-budget-usd", model[:max_budget_usd]) ++
      optional("--tools", Map.get(request, :tools)) ++
      optional("--agents", Map.get(request, :agents)) ++
      if(request.resume, do: ["--resume", session], else: ["--session-id", session])
  end

  defp command(request, executable, session, opts) do
    case Map.get(request, :as) do
      nil ->
        [executable | args(request, session)]

      user ->
        vars =
          Map.new(
            fixed_env() ++
              @trust ++ run_tag(opts) ++ loop_host(opts) ++ vm_env(opts) ++ turn_env(request)
          )

        unset = for {k, false} <- vars, do: ["-u", k]
        set = for {k, v} when is_binary(v) <- vars, do: "#{k}=#{v}"

        [sudo(opts), "-n", @lagrange_as, user, "sh", "-c", @as_user, "sh"] ++
          [request.cwd, "env"] ++
          List.flatten(unset) ++ set ++ [executable | args(request, session)]
    end
  end

  defp run_tag(opts) do
    case Keyword.get_lazy(opts, :run, fn -> System.get_env("LAGRANGE_LOOP_RUN") end) do
      nil -> []
      run -> [{"LAGRANGE_LOOP_RUN", run}]
    end
  end

  # `coding-loop/FR-10151`: sudo resets the environment, so a turn as another
  # account is handed the loop's host profile path (option `:loop_host`).
  defp loop_host(opts) do
    case Keyword.get_lazy(opts, :loop_host, fn -> System.get_env("LAGRANGE_LOOP_HOST") end) do
      host when is_binary(host) and host != "" -> [{"LAGRANGE_LOOP_HOST", host}]
      _ -> []
    end
  end

  defp fixed_env,
    do: [
      {"GATEHOUSE_ACTOR", "agent"},
      {"GATEHOUSE_LOOP", "1"},
      {"CLAUDECODE", false},
      {"GATEHOUSE_PREPUSH_BY", false}
    ]

  @doc """
  The turn's own variables: the request's `env`, then
  `LAGRANGE_LOOP_TURN_HOOK`, the path of the turn-waits hook the settings
  layer's `PreToolUse` entry runs (`coding-loop/FR-481`).
  """
  @spec env_vars(Lagrange.Loop.Agent.request()) :: [{String.t(), String.t() | false}]
  def env_vars(request), do: turn_env(request)

  @doc "The turn-waits hook the loop ships (`coding-loop/FR-481`)."
  @spec turn_hook() :: Path.t()
  def turn_hook, do: Application.app_dir(:lagrange_loop, "priv/hooks/turn-waits.sh")

  defp turn_env(request), do: request.env ++ [{"LAGRANGE_LOOP_TURN_HOOK", turn_hook()}]

  # The seat's share (`coding-loop/FR-419`): `opts` may pin `:seats`, `:cpus`, `:loop_env`.
  defp vm_env(opts), do: VmSchedulers.env(Keyword.take(opts, [:seats, :cpus, :loop_env]))

  defp optional(_flag, nil), do: []
  defp optional(flag, value), do: [flag, to_string(value)]

  defp env(request, prompt_file, opts) do
    [{"LAGRANGE_LOOP_PROMPT", prompt_file} | fixed_env()]
    |> Enum.concat(vm_env(opts) ++ turn_env(request))
    |> Map.new()
    |> Enum.to_list()
  end

  defp silent_minutes(opts), do: Keyword.get(opts, :silent_ms, @silent_ms) / 60_000

  defp collect(port, {on_call, on_event, silent} = on, events, partial, halted) do
    receive do
      {^port, {:data, {:noeol, chunk}}} ->
        collect(port, on, events, partial <> chunk, halted)

      {^port, {:data, {:eol, chunk}}} ->
        case decode(partial <> chunk) do
          nil ->
            collect(port, on, events, "", halted)

          event ->
            on_event.(event)
            events = [event | events]

            with {_key, %{context: context} = call} <- Stream.call(event),
                 :halt <- on_call.(context, call) do
              stop(port)
              {Enum.reverse(events), :halted, true}
            else
              _ -> collect(port, on, events, "", halted)
            end
        end

      {^port, {:exit_status, status}} ->
        {Enum.reverse(events), status, halted}
    after
      silent || :infinity ->
        stop(port)
        {Enum.reverse(events), :silent, halted}
    end
  end

  defp stop(port), do: Lagrange.Loop.Spawn.stop(port, 0)

  # coding-loop/FR-013: a CLI that refuses a session before its first turn may
  # print its usage limit line as plain text; it reads as the refused result.
  defp decode(line) do
    case JSON.decode(line) do
      {:ok, %{} = event} ->
        event

      _ ->
        if Regex.match?(Stream.limit_words(), line),
          do: %{"type" => "result", "is_error" => true, "result" => String.trim(line)}
    end
  end

  defp tail(events), do: events |> Enum.take(-3) |> inspect(limit: 20, printable_limit: 400)

  defp uuid do
    <<a::32, b::16, _::4, c::12, _::2, d::62>> = :crypto.strong_rand_bytes(16)

    <<a::32, b::16, 4::4, c::12, 2::2, d::62>>
    |> Base.encode16(case: :lower)
    |> then(fn hex ->
      Enum.join(
        [
          binary_part(hex, 0, 8),
          binary_part(hex, 8, 4),
          binary_part(hex, 12, 4),
          binary_part(hex, 16, 4),
          binary_part(hex, 20, 12)
        ],
        "-"
      )
    end)
  end
end
