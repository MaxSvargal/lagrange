defmodule Gatehouse.HeavyRun.Remote do
  @moduledoc """
  The other seats a repository names (`testing/FR-1347`, `testing/FR-1350`,
  design D4, D10): `heavy: [seats: [NAME: [host:, repo:, remote:]]]` in
  `.gatehouse.exs`, else the `handback: [host:, repo:]` seat, and the seats
  the host file `GATEHOUSE_HEAVY_SEATS` (`/etc/lagrange/heavy-seats.exs`)
  names for the main checkout's name (`testing/FR-1437`), or without a host
  file the user's `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs` (`testing/FR-1444`), none with
  `GATEHOUSE_LOCAL_ONLY=1`, and none on this machine (`testing/FR-1452`). Each
  is asked through `ssh HOST lagrange-lane-gate REPO heavy ...`
  (`deployment/FR-422`): its report, cached 30 s and given up after 20 s
  (`GATEHOUSE_SEAT_REPORT_MS`), a claim, renewal or settle of one of its
  tickets, and a run of a tree bundled as `Gatehouse.GateSlot.Offload`
  bundles a precommit.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Child
  alias Gatehouse.HeavyRun.{RawIO, Seat}

  @report_ms 20_000
  @cache_ms 30_000
  @started "lane-gate: seat "
  @lost 255
  @busy 75
  @stopped 143
  # A host that stops answering ends the call within a minute, and the host sees
  # its session close (`testing/FR-1405`).
  @ssh ~w(-o BatchMode=yes -o ConnectTimeout=10) ++
         ~w(-o ServerAliveInterval=15 -o ServerAliveCountMax=4)

  @verbs ~w(attach status cancel heavy seats killed seat-health admission stats load)

  @exec_ssh ~S(f="$1"; shift; exec ssh "$@" < "$f")

  @type seat :: %{
          required(:name) => String.t(),
          required(:host) => String.t(),
          required(:repo) => String.t(),
          required(:remote) => String.t(),
          optional(:fallback) => true
        }

  @doc """
  The remote seats `root`'s `.gatehouse.exs` names, then the host file's.
  `host_first: true` puts the host file's seats first, each group in its
  order: the lander's remote proof asks the fleet's check hosts before the
  host it runs on (`coding-loop/FR-682/S5`). `GATEHOUSE_LOCAL_ONLY=1` leaves none,
  but `parts: true` still gives them where `GATEHOUSE_PARTS=1` (testing/FR-12281).
  """
  @spec seats(Path.t() | nil, keyword()) :: [seat()]
  def seats(root, opts \\ [])
  def seats(nil, _opts), do: []

  def seats(root, opts) do
    parts? = opts[:parts] == true and Gatehouse.Config.env("GATEHOUSE_PARTS") == "1"

    if Gatehouse.Config.env("GATEHOUSE_LOCAL_ONLY") == "1" and not parts?,
      do: [],
      else: configured(root, opts)
  end

  @doc """
  The seats a check-host-first caller asks (`testing/FR-1456`): `ci: [seats:
  [NAME: [host:, repo:, remote:]]]` in `root`'s `.gatehouse.exs`, else
  `seats/1`; none with `GATEHOUSE_LOCAL_ONLY=1`.
  """
  @spec ci_seats(Path.t() | nil) :: [seat()]
  def ci_seats(nil), do: []

  def ci_seats(root) do
    cond do
      Gatehouse.Config.env("GATEHOUSE_LOCAL_ONLY") == "1" -> []
      (fleet = fleet_seats(root)) != [] -> fleet
      (own = ci_configured(root)) != [] -> own
      true -> configured(root, [])
    end
  end

  # `testing/FR-2075`: when the host's seats file, derived from the fleet's check hosts
  # (`mix host.fleet seats`), declares the repository, its seats are the CI seats in the
  # fleet's order. A `ci: [seats:]` entry only overrides the `repo:` and `remote:` of the
  # fleet seat of its name; an entry on a host the fleet does not list is refused with a
  # line naming the host.
  defp fleet_seats(root) do
    config = Gatehouse.Config.read(root)

    case host_seats(root) do
      [] ->
        []

      fleet ->
        overrides =
          ci(config)[:seats] |> List.wrap() |> Map.new(fn {n, o} -> {to_string(n), o} end)

        refuse_unlisted(root, overrides, fleet)
        here = this_machine()

        for seat <- fleet,
            seat = override(seat, overrides[seat.name]),
            seat = %{seat | host: target(root, seat.host)},
            machine(seat.host) not in here,
            resolves?(seat),
            do: seat
    end
  rescue
    _ -> []
  end

  defp override(seat, nil), do: seat

  defp override(seat, opts) when is_list(opts),
    do: %{seat | repo: opts[:repo] || seat.repo, remote: opts[:remote] || seat.remote}

  defp override(seat, _opts), do: seat

  defp refuse_unlisted(root, overrides, fleet) do
    listed = MapSet.new(fleet, &machine(target(root, &1.host)))
    names = MapSet.new(fleet, & &1.name)

    for {name, opts} <- overrides,
        not MapSet.member?(names, name),
        host = machine(target(root, (is_list(opts) && opts[:host]) || name)),
        not MapSet.member?(listed, host) do
      IO.puts(
        "ci seat #{name}: host #{host} is not a check host of the fleet; " <>
          "list it in the fleet file or drop the seat from .gatehouse.exs"
      )
    end

    :ok
  end

  defp ci_configured(root) do
    config = Gatehouse.Config.read(root)
    handback = Keyword.get(config, :handback, [])

    case ci(config)[:seats] do
      seats when is_list(seats) ->
        here = this_machine()

        for {name, opts} <- seats,
            seat = seat(to_string(name), opts, handback),
            seat = %{seat | host: target(root, seat.host)},
            machine(seat.host) not in here,
            resolves?(seat),
            do: seat

      _ ->
        []
    end
  rescue
    _ -> []
  end

  defp ci(config) do
    case Keyword.get(config, :ci) do
      ci when is_list(ci) -> ci
      _ -> []
    end
  end

  @doc """
  Asks `seats` in order to run `gate` on `root`'s tree (`start/4`'s `ref:`
  and `detach:`) until one starts it (`testing/FR-1455`). A round asks every
  seat; after a round in which a seat answered busy (exit 75 before the
  start), it prints one line per busy seat and asks again `retry_s` later,
  until `busy_s` have passed since the first ask. Both come from `opts`, else
  `ci: [retry_s:, busy_s:]`, else 30 and 600. `{:ran, status, seat}` or
  `{:detached, id, seat}` from the seat that started it, else
  `{:unavailable, ["SEAT: REASON", ...]}` with each seat's last reason.
  """
  @spec submit([seat()], Path.t(), String.t(), keyword()) ::
          {:ran, integer(), seat()}
          | {:detached, String.t(), seat()}
          | {:unavailable, [String.t()]}
  def submit(seats, root, gate, opts \\ []) do
    ci = ci(Gatehouse.Config.read(root))
    busy_s = opts[:busy_s] || ci[:busy_s] || 600
    retry_s = opts[:retry_s] || ci[:retry_s] || 30

    start_opts =
      opts |> Keyword.take([:ref, :detach, :hotfix, :files]) |> Keyword.put(:busy, true)

    asked = System.monotonic_time(:millisecond)

    ask(seats, root, gate, start_opts, {busy_s, retry_s, asked})
  end

  defp ask(seats, root, gate, opts, {busy_s, retry_s, asked} = bound, unfit \\ []) do
    answers =
      Enum.reduce_while(seats, [], fn seat, said ->
        case start(seat, root, gate, opts) do
          {:ran, status} ->
            {:halt, {:ran, status, seat}}

          {:detached, id} ->
            {:halt, {:detached, id, seat}}

          {kind, reason} ->
            if kind == :unfit,
              do: IO.puts("ci: #{seat.name} is unfit (#{reason}); no run goes there")

            {:cont, [{seat, kind, reason} | said]}
        end
      end)

    with said when is_list(said) <- answers do
      said = Enum.reverse(said)
      waited = div(System.monotonic_time(:millisecond) - asked, 1000)
      busy = for {seat, :busy, reason} <- said, do: {seat, reason}

      # `testing/FR-2075`: a seat that cannot fetch the repository's deps is unfit, said once
      # and never asked again.
      unfit_now = for {seat, :unfit, reason} <- said, do: {seat, reason}

      unfit = unfit ++ unfit_now

      seats =
        for seat <- seats, seat.name not in Enum.map(unfit, fn {u, _} -> u.name end), do: seat

      if busy != [] and waited < busy_s do
        for {seat, reason} <- busy,
            do:
              IO.puts(
                "ci: #{seat.name} is busy (#{reason}); asking again in #{retry_s} s " <>
                  "(#{waited} of #{busy_s} s waited)"
              )

        receive do
        after
          retry_s * 1000 -> :ok
        end

        ask(seats, root, gate, opts, bound, unfit)
      else
        reasons = for {seat, kind, reason} <- said, kind != :unfit, do: "#{seat.name}: #{reason}"

        {:unavailable,
         for({seat, reason} <- unfit, do: "#{seat.name}: unfit, #{reason}") ++ reasons}
      end
    end
  end

  defp configured(root, opts) do
    config = Gatehouse.Config.read(root)
    handback = Keyword.get(config, :handback, [])

    own =
      case Keyword.get(Keyword.get(config, :heavy, []), :seats) do
        seats when is_list(seats) ->
          for {name, opts} <- seats, seat = seat(to_string(name), opts, handback), do: seat

        _ ->
          List.wrap(seat(handback[:host], handback, handback))
      end

    own = for seat <- own, do: %{seat | host: target(root, seat.host)}
    here = this_machine()
    host = host_seats(root, opts)

    seats =
      (own ++ host)
      |> Enum.uniq_by(& &1.name)
      |> Enum.reject(&(machine(&1.host) in here))

    if opts[:host_first] == true do
      names = MapSet.new(host, & &1.name)
      {first, rest} = Enum.split_with(seats, &MapSet.member?(names, &1.name))
      first ++ rest
    else
      seats
    end
  rescue
    _ -> []
  end

  # A seat on this machine is its local seat already, so it is never asked over
  # ssh (`testing/FR-1452`): its host after any `user@`, against the hostname,
  # its first label, `localhost` and every interface address.
  defp this_machine do
    {:ok, name} = :inet.gethostname()
    name = to_string(name)

    addresses =
      case :inet.getifaddrs() do
        {:ok, ifs} -> for {_, opts} <- ifs, {:addr, a} <- opts, do: to_string(:inet.ntoa(a))
        _ -> []
      end

    Enum.uniq([name, hd(String.split(name, ".")), "localhost", "127.0.0.1", "::1" | addresses])
  end

  # A seat whose host resolves through neither ssh's config nor DNS is left
  # out with one line, not asked per run (`testing/FR-1651`).
  defp resolves?(seat) do
    name = machine(seat.host)

    resolved =
      Gatehouse.Hosts.address?(name) or resolves_name?(name) or
        case ssh_hostname(name) do
          {:ok, host} -> resolves_name?(host)
          :unknown -> true
        end

    unless resolved,
      do:
        IO.puts(
          "ci seat #{seat.name}: host #{name} does not resolve; " <>
            "name it in the hosts file or in .gatehouse.exs"
        )

    resolved
  end

  defp resolves_name?(name), do: match?({:ok, _}, :inet.gethostbyname(String.to_charlist(name)))

  defp ssh_hostname(name) do
    case System.cmd("sh", ["-c", ~S(exec ssh -G "$1" < /dev/null), "sh", name],
           env: Gatehouse.Config.child_env(),
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        Enum.find_value(String.split(out, "\n"), :unknown, fn
          "hostname " <> host -> {:ok, String.trim(host)}
          _ -> nil
        end)

      _ ->
        :unknown
    end
  rescue
    _ -> :unknown
  end

  defp machine(host) do
    host
    |> String.split("@")
    |> List.last()
    |> String.trim_leading("[")
    |> String.trim_trailing("]")
  end

  defp host_seats(root, opts \\ []) do
    file = Gatehouse.Config.env("GATEHOUSE_HEAVY_SEATS") || seats_file()
    repo = checkout(root)
    # A host's second seat runs in the clone `REPO-2`.
    repo = if opts[:parts] == true, do: String.replace(repo, ~r{-\d+\z}, ""), else: repo

    with true <- File.regular?(file),
         {rows, _} when is_list(rows) <- Code.eval_file(file),
         seats when is_list(seats) <-
           Enum.find_value(rows, fn {k, v} -> if to_string(k) == repo, do: v end) do
      for {name, opts} <- seats,
          seat = seat(to_string(name), Keyword.put_new(opts, :repo, repo), []),
          do: seat
    else
      _ -> []
    end
  rescue
    _ -> []
  end

  defp seats_file do
    host = Gatehouse.Config.override(:host_seats_file) || "/etc/lagrange/heavy-seats.exs"

    config =
      case Gatehouse.Config.env("XDG_CONFIG_HOME") do
        home when home in [nil, ""] -> Path.join(System.user_home!(), ".config")
        home -> home
      end

    if File.regular?(host), do: host, else: Path.join(config, "lagrange/heavy-seats.exs")
  end

  defp checkout(root) do
    case File.read(Path.join(root, ".git")) do
      {:ok, "gitdir: " <> gitdir} ->
        case String.split(String.trim(gitdir), "/.git/worktrees/") do
          [main, _] -> Path.basename(main)
          _ -> Path.basename(root)
        end

      _ ->
        Path.basename(root)
    end
  end

  defp seat(name, opts, handback) when is_binary(name) and name != "" do
    host = opts[:host] || name
    repo = opts[:repo] || handback[:repo] || basename(handback[:path])

    seat = %{name: name, host: host, repo: repo, remote: opts[:remote] || "server"}

    cond do
      not is_binary(repo) or repo == "" -> nil
      opts[:fallback] == true -> Map.put(seat, :fallback, true)
      true -> seat
    end
  end

  defp seat(_name, _opts, _handback), do: nil

  defp target(root, host) do
    case Gatehouse.Hosts.target(root, host) do
      {:ok, ssh} -> ssh
      {:unknown, _line} -> host
    end
  end

  defp basename(path) when is_binary(path) and path != "", do: Path.basename(path)
  defp basename(_path), do: nil

  @doc "The gate `lagrange-lane-gate` runs for a run of `kind`, nil for one it cannot run."
  @spec gate(String.t()) :: String.t() | nil
  def gate("prepush"), do: "prepush"
  def gate("mix precommit"), do: "precommit"
  def gate("step:" <> _ = kind), do: kind
  def gate("precommit-step:" <> _ = kind), do: kind
  def gate(_kind), do: nil

  defp files(%{"files" => [_ | _] = files}), do: ["--files", Enum.join(files, ",")]
  defp files(_ticket), do: []

  defp keep_going,
    do: if(Gatehouse.Config.env("GATEHOUSE_KEEP_GOING") == "1", do: ["--keep-going"], else: [])

  @doc "`seat`'s report, from this process's 30 s cache or asked now."
  @spec report(seat()) :: {:ok, map()} | {:error, String.t()}
  def report(seat) do
    key = {__MODULE__, :report, seat.name}
    now = System.monotonic_time(:millisecond)

    case Process.get(key) do
      {at, answer} when now - at < @cache_ms ->
        answer

      _ ->
        answer = ask(seat)
        Process.put(key, {now, answer})
        answer
    end
  end

  defp ask(seat) do
    case lane_gate(seat, ["heavy", "seat", "--json"], report_ms()) do
      {:ok, 0, out} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.reverse()
        |> Enum.find_value({:error, "answered no report"}, fn line ->
          case JSON.decode(line) do
            {:ok, %{"seat" => _} = report} -> {:ok, report}
            _ -> nil
          end
        end)

      {:ok, status, out} ->
        {:error, "answered exit #{status}#{said(out)}"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Runs `mix gatehouse.heavy ARGS` on `seat` (claim, renew, settle) with
  `input` on its stdin; its exit and output.
  """
  @spec heavy(seat(), [String.t()], String.t() | nil) ::
          {:ok, integer(), String.t()} | {:error, String.t()}
  def heavy(seat, args, input \\ nil), do: lane_gate(seat, ["heavy" | args], report_ms(), input)

  defp lane_gate(seat, args, timeout, input \\ nil) do
    file = input && temp("heavy-input")
    if file, do: File.write!(file, input)
    stdin = file || "/dev/null"

    child =
      Child.open(
        "sh",
        [
          "-c",
          @exec_ssh,
          "sh",
          stdin | @ssh ++ [seat.host, "lagrange-lane-gate", seat.repo | args]
        ],
        os_env: port_env(),
        deadline_ms: timeout,
        label: "ssh #{seat.name} lagrange-lane-gate #{hd(args)}"
      )

    try do
      case Child.collect(child) do
        {_out, _status, %{ended_by: :timeout}} ->
          {:error, "does not answer within #{div(report_ms(), 1000)} s"}

        {out, status, _info} ->
          {:ok, status, out}
      end
    after
      if file, do: File.rm(file)
    end
  end

  defp said(out) do
    case out |> String.split("\n", trim: true) |> List.last() do
      nil -> ""
      line -> ": " <> String.trim(line)
    end
  end

  defp report_ms do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_SEAT_REPORT_MS") || "") do
      {ms, ""} when ms > 0 -> ms
      _ -> @report_ms
    end
  end

  @doc """
  Runs `ticket` on `seat` from its root: a clean HEAD as it is,
  else the working tree as a commit outside every branch, bundled over the
  newest base `seat.remote` holds and piped to `lagrange-lane-gate REPO GATE`
  (and `--files F1,F2` for a ticket's `"files"`, `--keep-going` under
  `GATEHOUSE_KEEP_GOING=1`, `testing/FR-1835`).
  A ticket naming `sha` and `repo` goes as that commit of `repo`, by name
  (`GATE --commit=SHA`, no bundle) when the seat's mirror holds it
  (`testing/FR-1524`).
  Its output goes to this process's, the transport seconds (start to the
  host's seat line) to the history; a green run of the tree the host checked
  records that tree's verdict, and a green prepush of a clean HEAD its pass
  (`testing/FR-1487`). `{:ran, status}` once the host started it, else
  `{:refused, reason}`; a started run whose `ssh` exits 255 lost its host and
  prints a line naming it (`testing/FR-1405`). A run that exits 143,
  or a whole gate that exits 0 before its step table, is red and named stopped (`gates/FR-077`).
  """
  @spec run(map(), seat()) :: {:ran, integer()} | {:refused, String.t()}
  def run(ticket, seat) do
    root = ticket["root"] || ticket["cwd"]
    gate = gate(Seat.ticket_kind(ticket))
    started = System.monotonic_time(:millisecond)

    {source, head, named} =
      case ticket do
        %{"sha" => sha, "repo" => repo} when is_binary(sha) and is_binary(repo) ->
          {repo, sha, true}

        _ ->
          {root, Gatehouse.Gates.clean_head(root), false}
      end

    with {:ok, tree, args, bundle} <- send_as(seat, gate, source, head, named) do
      try do
        case stream(seat, args ++ keep_going() ++ files(ticket), bundle, started) do
          # `ssh` exits 255 for its own failure: the host may still be running
          # the gate, but this end cannot know how it ends (`testing/FR-1405`).
          {:stopped, _host_tree, status} ->
            stopped(ticket["id"], seat, status)

          {:started, _host_tree, @lost} ->
            IO.puts(
              "heavy run #{ticket["id"]}: #{seat.name} (#{seat.host}) lost the connection " <>
                "after the run started (ssh exit #{@lost}); no pass is recorded"
            )

            {:ran, @lost}

          {:started, host_tree, status} ->
            passed(seat, root, gate, tree, host_tree, head, status)
            {:ran, status}

          {:not_started, status, said} ->
            refusal(status, said, false)
        end
      after
        if bundle != "/dev/null", do: File.rm(bundle)
      end
    else
      {:error, reason} -> {:refused, reason}
    end
  end

  # A run the host did not start: busy for an exit 75 when the caller asked
  # to tell it apart (`testing/FR-1455`), else refused with the host's words.
  defp refusal(@busy, said, true) do
    if is_binary(said) and said =~ ~r/ is not ready: /,
      do: {:unfit, said},
      else: {:busy, said || "exit #{@busy}"}
  end

  # `gates/FR-077/S2`: a host that exits 0 and never started a run answered with something other than
  # a verdict, often another run's `heavy run ID: exit 0` line. It is no pass, and no refusal that sends
  # the run on to overflow: the run is red and the line is named.
  defp refusal(0, said, _busy?) do
    IO.puts(
      "remote run: the check host answered exit 0 without a run of its own" <>
        "#{if said, do: " (" <> said <> ")"}; no pass is recorded"
    )

    {:ran, 1}
  end

  defp refusal(status, said, _busy?),
    do: {:refused, "refused the run (exit #{status}#{if said, do: ": " <> said})"}

  # A ticket's own commit the seat's mirror already holds goes by name, with no
  # bundle; any other run as a bundle of `pack/3`.
  defp send_as(seat, gate, repo, sha, true) do
    if held?(seat, repo, sha) do
      {:ok, tree_of(repo, sha), [gate, "--commit=" <> sha], "/dev/null"}
    else
      send_as(seat, gate, repo, sha, false)
    end
  end

  defp send_as(seat, gate, root, head, false) do
    case pack(seat, root, head, by_name: true) do
      {:ok, tree, {:commit, sha}} -> {:ok, tree, [gate, "--commit=" <> sha], "/dev/null"}
      {:ok, tree, bundle} -> {:ok, tree, [gate], bundle}
      error -> error
    end
  end

  defp held?(seat, repo, sha) do
    case System.cmd("git", ["ls-remote", "--heads", seat.remote],
           cd: repo,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.map(&hd(String.split(&1, "\t")))
        |> Enum.any?(fn head ->
          match?(
            {_, 0},
            System.cmd("git", ["merge-base", "--is-ancestor", sha, head],
              cd: repo,
              stderr_to_stdout: true
            )
          )
        end)

      _ ->
        false
    end
  end

  # `rev`, a clean HEAD as it is, else the working tree as a commit, bundled
  # over the newest base `seat.remote` holds: its tree and the bundle's file.
  # `by_name: true` gives `{:commit, sha}` in place of the file for a commit the
  # mirror already holds (`coding-loop/FR-770`).
  defp pack(seat, root, rev, opts \\ []) do
    offload = offload()

    with {:ok, tree, commit} <- tree(offload, rev, root),
         {:ok, base} <- apply(offload, :base, [seat.remote, root]) do
      held = opts[:by_name] && apply(offload, :held, [base, commit, root])

      if is_binary(held) do
        {:ok, tree, {:commit, held}}
      else
        with {:ok, bundle} <- apply(offload, :bundle, [base, commit, root]),
             do: {:ok, tree, bundle}
      end
    end
  end

  @doc """
  Sends `rev` of `root` (the clean HEAD, else the working tree, when nil) to
  `lagrange-lane-gate REPO GATE` on `seat`, with `--detach` when `detach?`
  (`testing/FR-1446`). Attached, it streams the run and records a green
  run's verdict and a clean HEAD's prepush pass as `run/2` does; `{:ran, status}` once the
  host started it. Detached, `{:detached, id}` once the host started the run,
  else `{:refused, reason}` either way. With `busy: true` a host that
  answers exit 75 before it starts the run gives `{:busy, reason}` instead
  (`testing/FR-1455`). `hotfix: true` sends `--hotfix` with the gate, which marks
  the host's heavy ticket (`testing/FR-1499`). `files: [PATH]` sends a step's
  `--files`, and `GATEHOUSE_KEEP_GOING=1` sends `--keep-going` (`testing/FR-1835`).
  """
  @spec start(seat(), Path.t(), String.t(), keyword()) ::
          {:ran, integer()}
          | {:detached, String.t()}
          | {:refused, String.t()}
          | {:busy, String.t()}
  def start(seat, root, gate, opts \\ []) do
    head = Gatehouse.Gates.clean_head(root)
    busy? = opts[:busy] || false

    flags =
      if(opts[:hotfix], do: ["--hotfix"], else: []) ++
        keep_going() ++ files(%{"files" => opts[:files] || []})

    with {:ok, rev} <- rev(root, opts[:ref], head),
         {:ok, tree, bundle} <- pack(seat, root, rev) do
      try do
        if opts[:detach],
          do: detach(seat, gate, bundle, busy?, flags),
          else: attached(seat, gate, bundle, tree, head, root, busy?, flags)
      after
        File.rm(bundle)
      end
    else
      {:error, reason} -> {:refused, reason}
    end
  end

  defp rev(_root, nil, head), do: {:ok, head}

  defp rev(root, ref, _head) do
    case System.cmd("git", ["rev-parse", "--verify", "-q", ref <> "^{commit}"], cd: root) do
      {sha, 0} -> {:ok, String.trim(sha)}
      _ -> {:error, "#{ref} names no commit"}
    end
  end

  defp attached(seat, gate, bundle, tree, head, root, busy?, flags) do
    case stream(seat, [gate | flags], bundle, System.monotonic_time(:millisecond)) do
      {:stopped, _host_tree, status} ->
        stopped(nil, seat, status)

      {:started, host_tree, status} ->
        passed(seat, root, gate, tree, host_tree, head, status)
        {:ran, status}

      {:not_started, status, said} ->
        refusal(status, said, busy?)
    end
  end

  defp detach(seat, gate, bundle, busy?, flags) do
    {status, lines} = follow(seat, [gate, "--detach" | flags], bundle)

    case {status, Enum.find_value(lines, &detached_id/1)} do
      {0, id} when is_binary(id) -> {:detached, id}
      {@busy, nil} when busy? -> refusal(@busy, Enum.find(lines, &(String.trim(&1) != "")), true)
      _ -> {:refused, "refused the run (exit #{status})"}
    end
  end

  defp detached_id(line) do
    case Regex.run(~r/^lane-gate: run (\S+) of \S+ detached$/, line) do
      [_, id] -> id
      _ -> nil
    end
  end

  @doc """
  Runs `lagrange-lane-gate REPO ARGS` on `seat` with the file `stdin` (none
  when nil), printing each line as it comes but the first `skip` that are no
  run's state line; its exit and lines.
  """
  @spec follow(seat(), [String.t()], Path.t() | nil, non_neg_integer()) ::
          {integer(), [String.t()]}
  def follow(seat, args, stdin, skip \\ 0) do
    port =
      Port.open({:spawn_executable, System.find_executable("sh")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 65_536},
        {:env, port_env()},
        args: [
          "-c",
          ~S(f="$1"; shift; exec ssh "$@" < "$f"),
          "sh",
          stdin || "/dev/null"
          | @ssh ++ [seat.host, "lagrange-lane-gate", seat.repo | claimed(seat, args)]
        ]
      ])

    echo(port, [], "", skip)
  end

  @doc "Whether `line` is a run's state line (`deployment/FR-483`)."
  @spec state_line?(String.t()) :: boolean()
  def state_line?(line), do: String.starts_with?(line, "lane-gate: run ")

  defp echo(port, lines, partial, skip) do
    receive do
      {^port, {:data, {:noeol, part}}} ->
        echo(port, lines, partial <> part, skip)

      {^port, {:data, {:eol, part}}} ->
        line = partial <> part

        if skip == 0 or state_line?(line) do
          RawIO.write(line <> "\n")
          echo(port, [line | lines], "", skip)
        else
          echo(port, [line | lines], "", skip - 1)
        end

      {^port, {:exit_status, status}} ->
        {status, Enum.reverse(lines)}
    end
  end

  @doc """
  Records the verdict of the last ended run among `lines`, the state lines of
  `deployment/FR-483`, on its tree, once per run, and a green prepush of the
  clean HEAD's tree as the HEAD's pass (`testing/FR-1446`).
  """
  @spec settle(seat(), Path.t(), [String.t()]) :: :ok
  def settle(seat, root, lines) do
    case lines |> Enum.map(&ended/1) |> Enum.reject(&is_nil/1) |> List.last() do
      nil -> :ok
      {run, gate, tree, status} -> settle(seat, root, run, gate, tree, status)
    end
  end

  defp settle(_seat, _root, _run, _gate, _tree, status)
       when status in [75, 124] or status >= 128, do: :ok

  defp settle(seat, root, run, gate, tree, status) do
    unless (Gatehouse.Verdicts.fetch(root, tree, gate) || %{})["run"] == run do
      Gatehouse.Verdicts.record(root, %{
        tree: tree,
        gate: gate,
        status: if(status == 0, do: "ok", else: "failed"),
        seat: seat.name,
        run: run
      })
    end

    head = Gatehouse.Gates.clean_head(root)

    if status == 0 and gate == "prepush" and head != nil and tree_of(root, head) == tree,
      do: Gatehouse.Gates.record_commit("prepush", head, root, :remote)

    if status == 0 and gate == "prepush", do: keep_test_passes(root, tree)
    :ok
  end

  # A green prepush leaves the seat a pass for every test file of its tree;
  # the checkout holding that tree records the same keys (`testing/FR-1642`).
  defp keep_test_passes(root, tree) do
    if Gatehouse.Gates.tree_hash(root) == tree do
      store = Gatehouse.Tests.Store.default(root)
      graph = Gatehouse.Tests.Affected.graph(root, store)

      for {_test, key} <- Gatehouse.Tests.Closure.keys_in(graph, graph.tests),
          do: Gatehouse.Tests.Store.record(store, key)
    end

    :ok
  rescue
    error ->
      IO.puts("the seat's test passes were not kept here: #{Exception.message(error)}")
      :ok
  end

  # A green whole gate on the tree this end sent records that tree's verdict,
  # as a detached run's `settle/3` does, so a reader of `Gatehouse.Verdicts`
  # (the loop's staging verdict) sees a pass routed to a seat
  # (`testing/FR-1487`); a `step:NAME` run records none. A green prepush of a
  # clean HEAD also records the HEAD's pass. The seat's end line, when it
  # printed one, names the tree and the run (`coding-loop/FR-968`).
  defp passed(seat, root, gate, tree, {host_tree, run, 0}, head, 0),
    do: pass(seat, root, gate, tree, host_tree, head, run)

  defp passed(_seat, _root, _gate, _tree, {_host_tree, _run, _ended}, _head, _status), do: :ok

  defp passed(seat, root, gate, tree, host_tree, head, 0),
    do: pass(seat, root, gate, tree, host_tree, head, nil)

  defp passed(_seat, _root, _gate, _tree, _host_tree, _head, _status), do: :ok

  defp pass(seat, root, gate, tree, host_tree, head, run)
       when host_tree == tree and gate in ["precommit", "prepush"] do
    verdict = %{tree: tree, gate: gate, status: "ok", seat: seat.name}
    Gatehouse.Verdicts.record(root, if(run, do: Map.put(verdict, :run, run), else: verdict))

    if gate == "prepush" and head != nil,
      do: Gatehouse.Gates.record_commit("prepush", head, root, :remote)

    if gate == "prepush", do: keep_test_passes(root, tree)
    :ok
  end

  defp pass(_seat, _root, _gate, _tree, _host_tree, _head, _run), do: :ok

  # `gates/FR-077`: a whole gate that ended without its step table, or was
  # stopped by SIGTERM, is red and records no pass.
  defp stopped(id, seat, status) do
    run = if id, do: "heavy run #{id}", else: "remote run"

    IO.puts(
      "#{run}: #{seat.name} (#{seat.host}) stopped before the gate's step table " <>
        "(exit #{status}); no pass is recorded"
    )

    {:ran, if(status == 0, do: 1, else: status)}
  end

  defp tree_of(root, rev) do
    {tree, 0} = System.cmd("git", ["rev-parse", rev <> "^{tree}"], cd: root)
    String.trim(tree)
  end

  defp ended(line) do
    case Regex.run(
           ~r/^lane-gate: run (\S+) of \S+, gate (\S+), tree ([0-9a-f]+), exit (\d+)$/,
           line
         ) do
      [_, run, gate, tree, status] -> {run, gate, tree, String.to_integer(status)}
      _ -> nil
    end
  end

  defp tree(_offload, head, root) when is_binary(head) do
    {tree, 0} = System.cmd("git", ["rev-parse", head <> "^{tree}"], cd: root)
    {:ok, String.trim(tree), head}
  end

  defp tree(offload, nil, root), do: apply(offload, :snapshot, [root])

  defp port_env do
    for {name, value} <- Gatehouse.Config.child_env(),
        do: {String.to_charlist(name), if(value, do: String.to_charlist(value), else: false)}
  end

  # deployment/FR-2023: a prepush or the full suite carries the caller's grant.
  defp granted([gate | rest]) when gate in ["prepush", "step:gatehouse.lanes"],
    do: [gate | Gatehouse.PrepushGrant.args()] ++ rest

  defp granted(args), do: args

  # A run on a fallback seat claims with --fallback, refused there over its CPU ceiling (coding-loop/FR-1919).
  defp claimed(%{fallback: true}, [gate | _] = args) when gate not in @verbs,
    do: granted(args) ++ ["--fallback"]

  defp claimed(_seat, args), do: granted(args)

  defp stream(seat, gate_args, bundle, started) do
    gate = hd(gate_args)

    child =
      Child.open(
        "sh",
        [
          "-c",
          @exec_ssh,
          "sh",
          bundle | @ssh ++ [seat.host, "lagrange-lane-gate", seat.repo | claimed(seat, gate_args)]
        ],
        os_env: port_env(),
        label: "ssh #{seat.name} lagrange-lane-gate #{gate}"
      )

    run = %{
      tree: nil,
      before: [],
      partial: "",
      unfit: nil,
      table?: gate not in ["precommit", "prepush"]
    }

    {run, status, info} =
      Child.reduce(child, run, fn data, run -> lines(run, data, gate, started) end)

    if line = Child.bound_line(info), do: RawIO.write(line <> "\n")
    ended_stream(run, status, info)
  end

  defp lines(run, data, gate, started) do
    [partial | complete] = (run.partial <> data) |> String.split("\n") |> Enum.reverse()

    complete
    |> Enum.reverse()
    |> Enum.reduce(%{run | partial: partial}, &line(&2, &1, gate, started))
  end

  defp line(run, line, gate, started) do
    RawIO.write(line <> "\n")

    cond do
      # `testing/FR-2075`: the seat's own end line of a failed deps fetch, before any gate step.
      run.tree != nil and line =~ ~r/^lane-gate: seat \S+ of \S+ is not ready: / ->
        %{run | unfit: line}

      run.tree != nil ->
        %{run | tree: end_tree(line, run.tree), table?: run.table? or table?(gate, line)}

      String.starts_with?(line, @started) ->
        seconds = (System.monotonic_time(:millisecond) - started) / 1000
        record_transport(seconds)
        %{run | tree: started_tree(line)}

      true ->
        %{run | before: [line | run.before]}
    end
  end

  defp ended_stream(%{unfit: line}, @busy, _info) when is_binary(line),
    do: {:not_started, @busy, line}

  defp ended_stream(%{tree: tree, table?: table?}, status, _info)
       when tree != nil and status in [0, @stopped] do
    if table? and status == 0, do: {:started, tree, 0}, else: {:stopped, tree, status}
  end

  defp ended_stream(%{tree: tree}, status, _info) when tree != nil, do: {:started, tree, status}

  defp ended_stream(%{before: before}, status, info) do
    said = Child.bound_line(info) || Enum.find(before, &(String.trim(&1) != ""))
    {:not_started, status, said}
  end

  # The head of `Gatehouse.Gates.report/2`'s step table, or a precommit's
  # verdict already recorded on the tree.
  defp table?(gate, line),
    do: line == gate <> ":" or String.starts_with?(line, gate <> ": passed on tree ")

  defp record_transport(seconds) do
    queue = Gatehouse.HeavyRun.Queue.dir()

    Gatehouse.HeavyRun.Queue.Tickets.locked(queue, fn ->
      Seat.record("transport", seconds, 0, nil)
    end)
  end

  defp end_tree(line, tree) do
    case ended(line) do
      {run, _gate, ended, status} -> {ended, run, status}
      nil -> tree
    end
  end

  defp started_tree(line) do
    case Regex.run(~r/ runs tree ([0-9a-f]+)/, line) do
      [_, tree] -> tree
      _ -> ""
    end
  end

  # ⚠️ Read from `priv/mix/gate_slot.exs`, which a project loads before it compiles and
  # so cannot call compiled code.
  defp offload do
    module = Gatehouse.GateSlot.Offload

    unless Code.ensure_loaded?(module) do
      Code.put_compiler_option(:ignore_module_conflict, true)
      Code.require_file(gate_slot())
    end

    module
  end

  defp gate_slot do
    priv = Path.join(:code.priv_dir(:gatehouse) |> to_string(), "mix/gate_slot.exs")
    if File.exists?(priv), do: priv, else: Path.expand("../../../priv/mix/gate_slot.exs", __DIR__)
  end

  defp temp(name),
    do: Gatehouse.TempPath.path(name)
end
