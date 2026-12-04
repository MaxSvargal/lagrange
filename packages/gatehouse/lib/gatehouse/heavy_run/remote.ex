defmodule Gatehouse.HeavyRun.Remote do
  @moduledoc """
  The other seats a repository names (`testing/FR-1347`, `testing/FR-1350`,
  design D4, D10): `heavy: [seats: [NAME: [host:, repo:, remote:]]]` in
  `.gatehouse.exs`, else the `handback: [host:, repo:]` seat, and the seats
  the host file `GATEHOUSE_HEAVY_SEATS` (`/etc/lagrange/heavy-seats.exs`)
  names for the main checkout's name (`testing/FR-1437`), or without a host
  file the user's `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs` (`testing/FR-1444`), none with
  `GATEHOUSE_LOCAL_ONLY=1`. Each is asked through `ssh HOST lagrange-lane-gate
  REPO heavy ...` (`deployment/FR-422`): its report, cached 30 s and given up
  after 20 s (`GATEHOUSE_SEAT_REPORT_MS`), a claim, renewal or settle of one
  of its tickets, and a run of a tree bundled as `Gatehouse.GateSlot.Offload`
  bundles a precommit.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Seat

  @report_ms 20_000
  @cache_ms 30_000
  @started "lane-gate: seat "
  @lost 255
  # A host that stops answering ends the call within a minute, and the host sees
  # its session close (`testing/FR-1405`).
  @ssh ~w(-o BatchMode=yes -o ConnectTimeout=10) ++
         ~w(-o ServerAliveInterval=15 -o ServerAliveCountMax=4)

  @type seat :: %{name: String.t(), host: String.t(), repo: String.t(), remote: String.t()}

  @doc """
  The remote seats `root`'s `.gatehouse.exs` names, then the host file's.
  `host_first: true` puts the host file's seats first, each group in its
  order: the lander's remote proof asks the fleet's check hosts before the
  host it runs on (`coding-loop/FR-682/S5`).
  """
  @spec seats(Path.t() | nil, keyword()) :: [seat()]
  def seats(root, opts \\ [])
  def seats(nil, _opts), do: []

  def seats(root, opts) do
    if Gatehouse.Config.env("GATEHOUSE_LOCAL_ONLY") == "1", do: [], else: configured(root, opts)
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

    host = host_seats(root)
    seats = (own ++ host) |> Enum.uniq_by(& &1.name) |> Enum.reject(&self?/1)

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

  # A seat that is this machine as this user is the local seat, never asked
  # over SSH (`coding-loop/FR-773`). Only an address of this machine's
  # interfaces, `localhost` or its host name count, so no name is looked up.
  defp self?(%{host: host}) do
    {user, address} =
      case String.split(host, "@", parts: 2) do
        [user, address] -> {user, address}
        [address] -> {nil, address}
      end

    user in [nil, Gatehouse.Config.env("USER")] and this_machine?(address)
  end

  defp this_machine?(address) do
    {:ok, name} = :net.gethostname()

    address in ["localhost", to_string(name)] or
      case :inet.parse_address(String.to_charlist(address)) do
        {:ok, ip} -> ip in interface_addresses()
        _ -> false
      end
  end

  defp interface_addresses do
    case :inet.getifaddrs() do
      {:ok, interfaces} -> for {_name, opts} <- interfaces, {:addr, addr} <- opts, do: addr
      _ -> []
    end
  end

  defp host_seats(root) do
    file = Gatehouse.Config.env("GATEHOUSE_HEAVY_SEATS") || seats_file()
    repo = checkout(root)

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

    if is_binary(repo) and repo != "",
      do: %{name: name, host: host, repo: repo, remote: opts[:remote] || "server"}
  end

  defp seat(_name, _opts, _handback), do: nil

  defp basename(path) when is_binary(path) and path != "", do: Path.basename(path)
  defp basename(_path), do: nil

  @doc "The gate `lagrange-lane-gate` runs for a run of `kind`, nil for one it cannot run."
  @spec gate(String.t()) :: String.t() | nil
  def gate("prepush"), do: "prepush"
  def gate("mix precommit"), do: "precommit"
  def gate("step:" <> _ = kind), do: kind
  def gate("precommit-step:" <> _ = kind), do: kind
  def gate(_kind), do: nil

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

    port =
      Port.open({:spawn_executable, System.find_executable("sh")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:env, port_env()},
        args: [
          "-c",
          ~S(f="$1"; shift; exec ssh "$@" < "$f"),
          "sh",
          stdin | @ssh ++ [seat.host, "lagrange-lane-gate", seat.repo | args]
        ]
      ])

    deadline = System.monotonic_time(:millisecond) + timeout

    try do
      collect(port, deadline, "")
    after
      if file, do: File.rm(file)
    end
  end

  defp collect(port, deadline, out) do
    receive do
      {^port, {:data, data}} -> collect(port, deadline, out <> data)
      {^port, {:exit_status, status}} -> {:ok, status, out}
    after
      max(deadline - System.monotonic_time(:millisecond), 0) ->
        with {:os_pid, pid} <- Port.info(port, :os_pid),
             do: System.cmd("kill", ["-9", Integer.to_string(pid)], stderr_to_stdout: true)

        {:error, "does not answer within #{div(report_ms(), 1000)} s"}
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
  newest base `seat.remote` holds and piped to `lagrange-lane-gate REPO GATE`.
  A ticket naming `sha` and `repo` goes as that commit of `repo`, by name
  (`GATE --commit=SHA`, no bundle) when the seat's mirror holds it
  (`testing/FR-1524`).
  Its output goes to this process's, the transport seconds (start to the
  host's seat line) to the history; a green prepush of a clean HEAD the host
  checked records its pass. `{:ran, status}` once the host started it, else
  `{:refused, reason}`; a started run whose `ssh` exits 255 lost its host and
  prints a line naming it (`testing/FR-1405`).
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
        case stream(seat, args, bundle, started) do
          # `ssh` exits 255 for its own failure: the host may still be running
          # the gate, but this end cannot know how it ends (`testing/FR-1405`).
          {:started, _host_tree, @lost} ->
            IO.puts(
              "heavy run #{ticket["id"]}: #{seat.name} (#{seat.host}) lost the connection " <>
                "after the run started (ssh exit #{@lost}); no pass is recorded"
            )

            {:ran, @lost}

          {:started, host_tree, status} ->
            if status == 0 and gate == "prepush" and head != nil and host_tree == tree,
              do: Gatehouse.Gates.record_commit("prepush", head, root)

            {:ran, status}

          {:refused, _} = refused ->
            refused
        end
      after
        if bundle != "/dev/null", do: File.rm(bundle)
      end
    else
      {:error, reason} -> {:refused, reason}
    end
  end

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

    File.cd!(root, fn ->
      with {:ok, tree, commit} <- tree(offload, rev, root),
           {:ok, base} <- apply(offload, :base, [seat.remote]) do
        held = opts[:by_name] && apply(offload, :held, [base, commit])

        if is_binary(held) do
          {:ok, tree, {:commit, held}}
        else
          with {:ok, bundle} <- apply(offload, :bundle, [base, commit]), do: {:ok, tree, bundle}
        end
      end
    end)
  end

  @doc """
  Sends `rev` of `root` (the clean HEAD, else the working tree, when nil) to
  `lagrange-lane-gate REPO GATE` on `seat`, with `--detach` when `detach?`
  (`testing/FR-1446`). Attached, it streams the run and records a green
  prepush of the clean HEAD's tree as `run/2` does; `{:ran, status}` once the
  host started it. Detached, `{:detached, id}` once the host started the run,
  else `{:refused, reason}` either way.
  """
  @spec start(seat(), Path.t(), String.t(), keyword()) ::
          {:ran, integer()} | {:detached, String.t()} | {:refused, String.t()}
  def start(seat, root, gate, opts \\ []) do
    head = Gatehouse.Gates.clean_head(root)

    with {:ok, rev} <- rev(root, opts[:ref], head),
         {:ok, tree, bundle} <- pack(seat, root, rev) do
      try do
        if opts[:detach],
          do: detach(seat, gate, bundle),
          else: attached(seat, gate, bundle, tree, head, root)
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

  defp attached(seat, gate, bundle, tree, head, root) do
    case stream(seat, [gate], bundle, System.monotonic_time(:millisecond)) do
      {:started, host_tree, status} ->
        if status == 0 and gate == "prepush" and head != nil and host_tree == tree,
          do: Gatehouse.Gates.record_commit("prepush", head, root)

        {:ran, status}

      refused ->
        refused
    end
  end

  defp detach(seat, gate, bundle) do
    {status, lines} = follow(seat, [gate, "--detach"], bundle)

    case {status, Enum.find_value(lines, &detached_id/1)} do
      {0, id} when is_binary(id) -> {:detached, id}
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
  when nil), printing each line as it comes; its exit and lines.
  """
  @spec follow(seat(), [String.t()], Path.t() | nil) :: {integer(), [String.t()]}
  def follow(seat, args, stdin) do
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
          | @ssh ++ [seat.host, "lagrange-lane-gate", seat.repo | granted(args)]
        ]
      ])

    echo(port, [], "")
  end

  defp echo(port, lines, partial) do
    receive do
      {^port, {:data, {:noeol, part}}} ->
        echo(port, lines, partial <> part)

      {^port, {:data, {:eol, part}}} ->
        line = partial <> part
        IO.puts(line)
        echo(port, [line | lines], "")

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
      do: Gatehouse.Gates.record_commit("prepush", head, root)

    :ok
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

  defp tree(offload, nil, _root), do: apply(offload, :snapshot, [])

  # The `:env` override of `Gatehouse.Config.env/1` for an `ssh` port.
  defp port_env do
    for {name, value} <- Gatehouse.Config.child_env(),
        do: {String.to_charlist(name), if(value, do: String.to_charlist(value), else: false)}
  end

  # deployment/FR-2023: a prepush or the full suite carries the caller's grant.
  defp granted([gate | rest]) when gate in ["prepush", "step:gatehouse.lanes"],
    do: [gate | Gatehouse.PrepushGrant.args()] ++ rest

  defp granted(args), do: args

  defp stream(seat, args, bundle, started) do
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
          bundle | @ssh ++ [seat.host, "lagrange-lane-gate", seat.repo | granted(args)]
        ]
      ])

    listen(port, nil, [], "", started)
  end

  defp listen(port, tree, before, partial, started) do
    receive do
      {^port, {:data, {:noeol, part}}} ->
        listen(port, tree, before, partial <> part, started)

      {^port, {:data, {:eol, part}}} ->
        line = partial <> part
        IO.puts(line)

        cond do
          tree != nil ->
            listen(port, tree, before, "", started)

          String.starts_with?(line, @started) ->
            seconds = (System.monotonic_time(:millisecond) - started) / 1000
            record_transport(seconds)
            listen(port, started_tree(line), before, "", started)

          true ->
            listen(port, nil, [line | before], "", started)
        end

      {^port, {:exit_status, status}} when tree != nil ->
        {:started, tree, status}

      {^port, {:exit_status, status}} ->
        said = Enum.find(before, &(String.trim(&1) != ""))
        {:refused, "refused the run (exit #{status}#{if said, do: ": " <> said})"}
    end
  end

  defp record_transport(seconds) do
    queue = Gatehouse.HeavyRun.Queue.dir()

    Gatehouse.HeavyRun.Queue.Tickets.locked(queue, fn ->
      Seat.record("transport", seconds, 0, nil)
    end)
  end

  defp started_tree(line) do
    case Regex.run(~r/ runs tree ([0-9a-f]+)/, line) do
      [_, tree] -> tree
      _ -> ""
    end
  end

  # The offload's snapshot, base and bundle, from `priv/mix/gate_slot.exs`,
  # which a project loads before it compiles and so cannot call compiled code.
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
    do:
      Path.join(
        System.tmp_dir!(),
        "#{name}-#{System.pid()}-#{System.unique_integer([:positive])}"
      )
end
