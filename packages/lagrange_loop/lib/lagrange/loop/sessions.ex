defmodule Lagrange.Loop.Sessions do
  @moduledoc """
  The agent CLI sessions the loop starts or a launcher adds
  (`coding-loop/FR-1884`), one settings row `session:<id>` each, and the
  resume of a session the usage limit stopped (`coding-loop/FR-1885`,
  `coding-loop/FR-1886`): `pass/1` reads each recorded log after its last
  marker line and, at the reset plus a margin, appends a marker and resumes
  the same session id with its flags and `continue_prompt/0`. `findings/1`
  are the health pass's session alerts (`coding-loop/FR-1887`).
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Loop.Agent.Stream
  alias Lagrange.Loop.LimitHold
  alias Lagrange.Loop.Store.Setting

  @prefix "session:"
  @marker "[lagrange-loop] resume "
  @prompt "Your usage limit has reset. Continue the task from where you stopped; do not redo steps that are done."
  @reset ~r/resets\s+(?:at\s+)?(?:([A-Z][a-z]{2})\s+(\d{1,2}),?\s+(?:at\s+)?)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)(?:\s*\(([^)]+)\))?/i
  @ended ~r/(?:^|\s)[A-Z][A-Z0-9_]*-(?:DONE|FAILED)\b|^\s*(?:DONE|FAILED)\s*$/m
  @months ~w(jan feb mar apr may jun jul aug sep oct nov dec)
  @open ~w(running waiting resumed)
  @lagrange_as "/usr/local/bin/lagrange-as"

  @doc "The prompt a resumed session gets."
  @spec continue_prompt() :: String.t()
  def continue_prompt, do: @prompt

  @doc """
  Records a session from `attrs` (string keys: `id`, `kind`, `account`,
  `user`, `cwd`, `model`, `flags`, `log`), state `running` and no resume,
  replacing any record of that id.
  """
  @spec add(map()) :: :ok
  def add(%{"id" => id} = attrs) do
    put(
      Map.merge(
        %{"kind" => "lane", "flags" => [], "state" => "running", "resumes" => 0},
        Map.take(attrs, ~w(id kind account user cwd model flags log))
      )
      |> Map.put("id", id)
    )
  end

  @doc "The record of session `id`, or nil."
  @spec get(String.t()) :: map() | nil
  def get(id) do
    case Ash.get(Setting, @prefix <> id) do
      {:ok, %{value: value}} -> decode(value)
      _ -> nil
    end
  end

  @doc """
  When a session of the directory `cwd`, a subagent's included, last wrote its
  record in the session store `store`; nil for no record.
  """
  @spec wrote(Path.t() | nil, Path.t() | nil) :: DateTime.t() | nil
  def wrote(store, cwd) when is_binary(store) and is_binary(cwd) do
    dir = Path.join(store, Lagrange.Loop.Agent.Cli.slug(cwd))

    times =
      for pattern <- ["*.jsonl", "*/subagents/*.jsonl"],
          path <- Path.wildcard(Path.join(dir, pattern)),
          {:ok, %{mtime: at}} <- [File.stat(path, time: :posix)],
          do: at

    if times != [], do: times |> Enum.max() |> DateTime.from_unix!()
  end

  def wrote(_store, _cwd), do: nil

  @doc "Every record, oldest first."
  @spec list() :: [map()]
  def list do
    for %{key: @prefix <> _, value: value} <- Ash.read!(Setting),
        %{} = record <- [decode(value)] do
      record
    end
    |> Enum.sort_by(&{&1["at"] || "", &1["id"]})
  end

  @doc "One line per record, as `mix lagrange.loop sessions` prints them."
  @spec lines() :: [String.t()]
  def lines do
    for r <- list() do
      Enum.join(
        [
          r["id"],
          r["kind"],
          r["account"] || "-",
          r["user"] || "-",
          r["cwd"] || "-",
          r["model"] || "-",
          Enum.join(r["flags"] || [], " "),
          r["log"] || "-",
          r["state"],
          "resumes #{r["resumes"] || 0}",
          r["resume_at"] || "-",
          r["reason"] || ""
        ],
        "\t"
      )
    end
  end

  @doc """
  Records the slot turn `result` ran on `account` for `request`, of `kind`:
  state `limited` when the turn ended on a usage limit refusal, else `ended`.
  Keeps the resume count of an earlier record of the session.
  """
  @spec turn(map(), map(), term(), String.t()) :: :ok
  def turn(account, request, {:ok, %{session_id: id, events: events}}, kind)
      when is_binary(id) do
    record(account, request, id, events, kind)
  rescue
    # A record that cannot be written never fails the turn it describes.
    e -> Logger.warning("session record #{id} not written: #{Exception.message(e)}")
  end

  def turn(_account, _request, _result, _kind), do: :ok

  defp record(account, request, id, events, kind) do
    limit = Stream.limit(events)
    old = get(id) || %{}

    put(%{
      "id" => id,
      "kind" => kind,
      "account" => account.dir,
      "user" => account.user,
      "cwd" => request.cwd,
      "model" => request.model[:model],
      "flags" => [],
      "log" => nil,
      "state" => if(limit, do: "limited", else: "ended"),
      "resumes" => old["resumes"] || 0,
      "reset_at" => limit && limit.resets_at && iso(DateTime.from_unix!(limit.resets_at)),
      "reason" => limit && limit.text
    })
  end

  @doc """
  The request that resumes the refused slot turn `refused` on its session
  with `continue_prompt/0` while its record has fewer than `max` resumes,
  counting the resume; else `request` as it is (`coding-loop/FR-1885`).
  """
  @spec resume_request(map(), term(), non_neg_integer()) :: map()
  def resume_request(request, {:ok, %{session_id: id}}, max) when is_binary(id) do
    record = get(id) || %{"id" => id}

    if (record["resumes"] || 0) < max do
      put(Map.merge(record, %{"state" => "resumed", "resumes" => (record["resumes"] || 0) + 1}))
      %{request | resume: id, prompt: @prompt}
    else
      request
    end
  end

  def resume_request(request, _refused, _max), do: request

  @doc """
  One resume step over every open record with a log. Options: `:now`,
  `:resumes` (the most resumes, default 3), `:margin` (seconds after the
  reset, default 120), `:limit_wait` (seconds after the log's last write
  for a limit line with no reset, default 1800), and the seams `:mtime`
  (the log's last write), `:offset` (a zone's offset in seconds), `:hold`
  (an account's hold end) and `:runner` (starts a resume, `:ok` or
  `{:error, reason}`). `:accounts` is the turn pool (`dir` and `user` each):
  a session stopped on its limit resumes at once on another of them with no
  hold, and a `limited` slot turn's record moves off its reset while one has
  room (`coding-loop/FR-013`).
  """
  @spec pass(keyword()) :: [{String.t(), String.t()}]
  def pass(opts \\ []) do
    for r <- list(),
        state = step_of(r, opts),
        do: state
  end

  defp step_of(%{"state" => state, "log" => log} = r, opts)
       when state in @open and is_binary(log),
       do: step(r, opts)

  # `coding-loop/FR-013`: a slot turn stopped on its limit moves to an account
  # with room through its loop; it waits on no reset while one has room.
  defp step_of(%{"state" => "limited"} = r, opts) do
    case room(r, opts) do
      nil -> nil
      a -> moved(r, %{"state" => "moved", "reason" => "its loop runs the turn on #{a.dir}"})
    end
  end

  defp step_of(_r, _opts), do: nil

  # Another account of `:accounts` with no hold, or nil.
  defp room(r, opts) do
    hold = Keyword.get(opts, :hold, &LimitHold.until/1)

    Enum.find(
      Keyword.get(opts, :accounts, []),
      &(is_binary(&1.dir) and &1.dir != r["account"] and hold.(&1.dir) == nil)
    )
  end

  @doc """
  The open records whose log ends, after its last resume marker, on a limit
  line: `{record, line, reset}`, with the seams of `pass/1`
  (`coding-loop/FR-1960`).
  """
  @spec stopped(keyword()) :: [{map(), String.t(), DateTime.t()}]
  def stopped(opts \\ []) do
    for r <- list(),
        r["state"] in @open,
        is_binary(r["log"]),
        {:ok, text} <- [File.read(r["log"])],
        text = after_marker(text),
        not Regex.match?(@ended, text),
        line = limit_line(text),
        do: {r, line, reset_at(line, r["log"], opts)}
  end

  defp step(r, opts) do
    case File.read(r["log"]) do
      {:ok, text} -> step(r, after_marker(text), opts)
      {:error, _} -> nil
    end
  end

  defp step(r, text, opts) do
    now = opts[:now] || DateTime.utc_now()
    max = Keyword.get(opts, :resumes, 3)

    cond do
      Regex.match?(@ended, text) ->
        moved(r, %{"state" => "ended", "resume_at" => nil})

      line = limit_line(text) ->
        stopped(r, line, now, max, opts)

      r["state"] == "waiting" ->
        moved(r, %{"state" => "running", "resume_at" => nil})

      true ->
        nil
    end
  end

  # The log ends on the limit `line`: give up, wait for the reset (or the
  # account's hold when later) plus the margin, or resume.
  defp stopped(r, line, now, max, opts) do
    reset = reset_at(line, r["log"], opts)
    hold = Keyword.get(opts, :hold, &LimitHold.until/1).(r["account"] || "")
    from = if hold && DateTime.after?(hold, reset), do: hold, else: reset
    due = DateTime.add(from, Keyword.get(opts, :margin, 120), :second)

    other = room(r, opts)

    cond do
      (r["resumes"] || 0) >= max ->
        moved(r, %{
          "state" => "given_up",
          "resume_at" => nil,
          "reason" => "stopped on the usage limit again after #{max} resumes: #{line}"
        })

      DateTime.before?(now, due) and other != nil ->
        r
        |> Map.merge(%{"account" => other.dir, "user" => other.user})
        |> resume(now, max, opts)

      DateTime.before?(now, due) ->
        moved(r, %{
          "state" => "waiting",
          "reset_at" => iso(reset),
          "resume_at" => iso(due),
          "reason" => line
        })

      true ->
        resume(r, now, max, opts)
    end
  end

  defp moved(r, changes) do
    record = Map.merge(r, changes)

    if record != r do
      put(record)
      {r["id"], record["state"]}
    end
  end

  defp resume(r, now, max, opts) do
    n = (r["resumes"] || 0) + 1

    File.write!(
      r["log"],
      "\n#{@marker}#{n} of #{max} of session #{r["id"]} at #{iso(now)}; the usage limit line above is old\n",
      [:append]
    )

    spec = %{
      id: r["id"],
      cwd: r["cwd"],
      user: r["user"],
      account: r["account"],
      log: r["log"],
      argv: argv(r)
    }

    case Keyword.get(opts, :runner, &start/1).(spec) do
      :ok ->
        moved(r, %{"state" => "resumed", "resumes" => n, "resume_at" => nil, "reason" => nil})

      {:error, reason} ->
        moved(r, %{
          "state" => "resume_failed",
          "resumes" => n,
          "resume_at" => nil,
          "reason" => "the resume did not start: #{reason}"
        })
    end
  end

  defp argv(r) do
    flags = r["flags"] || []
    model = if r["model"] && "--model" not in flags, do: ["--model", r["model"]], else: []
    ["claude", "-p", @prompt, "--resume", r["id"]] ++ flags ++ model
  end

  @start ~S"""
  cd "$1" || exit 1
  log=$2
  shift 2
  nohup "$@" >> "$log" 2>&1 < /dev/null &
  """

  @doc """
  Starts a resume `spec` detached in its `cwd`, its output appended to its
  `log`: as `spec.user` through `sudo -n lagrange-as` when it names another
  Unix user, else with the account's `CLAUDE_CONFIG_DIR`.
  """
  @spec start(map()) :: :ok | {:error, String.t()}
  def start(spec) do
    own = System.get_env("USER")

    {cmd, args, env} =
      if spec.user && spec.user != own,
        do:
          {"sudo",
           ["-n", @lagrange_as, spec.user, "sh", "-c", @start, "sh", spec.cwd, spec.log] ++
             spec.argv, []},
        else:
          {"sh", ["-c", @start, "sh", spec.cwd, spec.log] ++ spec.argv,
           if(spec.account, do: [{"CLAUDE_CONFIG_DIR", spec.account}], else: [])}

    case Lagrange.Loop.Spawn.cmd(cmd, args, env: env, stderr_to_stdout: true, deadline: 60_000) do
      {_, 0} -> :ok
      {out, status} -> {:error, "exit #{status}: #{String.slice(String.trim(out), 0, 300)}"}
    end
  rescue
    e -> {:error, Exception.message(e)}
  end

  @doc """
  The health pass's resume step and findings: `pass/1` with the loop `config`
  (`session_resumes:`, `resume_margin_seconds:`, `limit_wait:`) over `seams`,
  then `findings/1`. A step that raises is one finding and stops no other check.
  """
  @spec health(DateTime.t(), keyword(), keyword()) :: [map()]
  def health(now, config, seams) do
    base = [
      now: now,
      resumes: config[:session_resumes] || 3,
      margin: config[:resume_margin_seconds] || 120,
      limit_wait: config[:limit_wait] || 1800
    ]

    pass(Keyword.merge(base, seams))
    findings(now)
  rescue
    e ->
      [
        %{
          key: "session:pass",
          cause: "the session resume step raised: #{Exception.message(e)}",
          evidence: "loop database settings rows #{@prefix}*",
          act: "read `mix lagrange.loop sessions` and fix the record the error names"
        }
      ]
  end

  @doc """
  The health pass's session findings (`coding-loop/FR-1887`): one per
  session waiting on a reset, and one per resume that failed or ran out.
  """
  @spec findings(DateTime.t()) :: [map()]
  def findings(now \\ DateTime.utc_now()) do
    for r <- list(), f = finding(r, now), do: f
  end

  defp finding(%{"state" => "waiting"} = r, _now) do
    %{
      key: "session:waiting:" <> r["id"],
      cause:
        "the #{r["kind"]} session #{r["id"]} on #{r["account"]} stopped on its usage limit " <>
          "(reset #{r["reset_at"]}); the loop resumes it at #{r["resume_at"]}",
      evidence: r["log"] || "loop database settings row #{@prefix}#{r["id"]}",
      act: "nothing before #{r["resume_at"]}; read the log after the resume"
    }
  end

  defp finding(%{"state" => "limited", "reset_at" => at} = r, now) when is_binary(at) do
    {:ok, reset, _} = DateTime.from_iso8601(at)

    if DateTime.diff(now, reset) < 3600 do
      %{
        key: "session:waiting:" <> r["id"],
        cause:
          "the #{r["kind"]} turn #{r["id"]} on #{r["account"]} stopped on its usage limit; " <>
            "its loop resumes it after the reset at #{at}",
        evidence: "loop database settings row #{@prefix}#{r["id"]}",
        act: "nothing before #{at}"
      }
    end
  end

  defp finding(%{"state" => state} = r, _now) when state in ["resume_failed", "given_up"] do
    %{
      key: "session:failed:" <> r["id"],
      cause: "the #{r["kind"]} session #{r["id"]} on #{r["account"]} is #{state}: #{r["reason"]}",
      evidence: r["log"] || "loop database settings row #{@prefix}#{r["id"]}",
      act:
        "resume it by hand with claude -p --resume #{r["id"]} in #{r["cwd"]}, then " <>
          "`mix lagrange.loop sessions add #{r["id"]}` to record it again"
    }
  end

  defp finding(_r, _now), do: nil

  defp after_marker(text) do
    case :binary.matches(text, @marker) do
      [] ->
        text

      matches ->
        {at, _} = List.last(matches)
        rest = binary_part(text, at, byte_size(text) - at)

        case String.split(rest, "\n", parts: 2) do
          [_marker, after_it] -> after_it
          [_marker] -> ""
        end
    end
  end

  defp limit_line(text) do
    line =
      text
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
      |> List.last()

    if line && Regex.match?(Stream.limit_words(), line), do: line
  end

  defp reset_at(line, log, opts) do
    written = Keyword.get(opts, :mtime, &mtime/1).(log)

    case Regex.run(@reset, line) do
      [_ | parts] ->
        [mon, day, hour, min, half | zone] = parts ++ List.duplicate("", 6 - length(parts))
        zone = List.first(zone, "")
        offset = if zone == "", do: 0, else: Keyword.get(opts, :offset, &offset/1).(zone)
        local = DateTime.add(written, offset, :second)

        time =
          Time.new!(hour24(hour, half), if(min == "", do: 0, else: String.to_integer(min)), 0)

        at = next_local(local, mon, day, time)
        DateTime.add(at, -offset, :second)

      nil ->
        DateTime.add(written, Keyword.get(opts, :limit_wait, 1800), :second)
    end
  end

  defp hour24(hour, half) do
    h = rem(String.to_integer(hour), 12)
    if String.downcase(half) == "pm", do: h + 12, else: h
  end

  defp next_local(local, "", _day, time) do
    at = DateTime.new!(DateTime.to_date(local), time)
    if DateTime.after?(at, local), do: at, else: DateTime.add(at, 86_400, :second)
  end

  defp next_local(local, mon, day, time) do
    month = Enum.find_index(@months, &(&1 == String.downcase(mon))) + 1
    at = DateTime.new!(Date.new!(local.year, month, String.to_integer(day)), time)

    if DateTime.after?(at, local),
      do: at,
      else: DateTime.new!(Date.new!(local.year + 1, month, String.to_integer(day)), time)
  end

  defp mtime(path) do
    {:ok, %File.Stat{mtime: mtime}} = File.stat(path, time: :posix)
    DateTime.from_unix!(mtime)
  end

  defp offset(zone) do
    case Lagrange.Loop.Spawn.cmd("date", ["+%z"], env: [{"TZ", zone}], deadline: 10_000) do
      {<<sign, h::binary-size(2), m::binary-size(2), _::binary>>, 0} when sign in [?+, ?-] ->
        s = String.to_integer(h) * 3600 + String.to_integer(m) * 60
        if sign == ?-, do: -s, else: s

      _ ->
        0
    end
  end

  defp put(%{"id" => id} = record) do
    record = Map.put_new(record, "at", iso(DateTime.utc_now()))
    Ash.create!(Setting, %{key: @prefix <> id, value: JSON.encode!(record)}, action: :put)
    :ok
  end

  defp decode(value) do
    case JSON.decode(value || "") do
      {:ok, %{} = record} -> record
      _ -> nil
    end
  end

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
