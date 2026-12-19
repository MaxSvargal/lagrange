defmodule Lagrange.Loop.HostFaults do
  @moduledoc """
  Host faults and check-host run ends as inbox items for the orchestrator
  (`coding-loop/FR-1620`): a failed system or user unit on a host of the
  fleet, a host that does not answer, a land queue with no lander, and the
  end of a recorded `lagrange-lane-gate` run. `tick/2` opens each fault
  once, keyed by its subject, and closes the item of a fault a later read
  no longer finds; a closed key does not open again within one hour.

  Options, each a seam the watch fills in: `:fleet` (hosts, each
  `%{name:, accounts: [%{name:, user: boolean}], ignore_units: [String.t()]}`),
  `:units` (`(host, account) -> {:ok, [unit]} | :unreachable`), `:land`
  (`root -> %{lander: map | nil, queue: [entry]}`), `:land_limits`
  (`%{settle_s:, max_wait_s:}`), `:runs` (`root -> [%{run:, repo:}]`),
  `:gate_status` (`(repo, run) -> :running | {:ended, exit, seat} | :error`)
  and `:now`.
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Item, LedgerEntry, Setting}

  @reopen_s 3600
  @ssh_s 20
  @units_every_s 300

  @doc "Reads every fault of this tick and keeps the items of `root` to match."
  @spec tick(Path.t(), keyword()) :: :ok
  def tick(root, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    if opts[:fleet] || units_due?(root, now), do: units(root, opts, now)
    lander(root, opts, now)
    gates(root, opts)
    :ok
  end

  # The unit read costs an ssh per host: the watch does it every `@units_every_s`.
  @doc "The watch's call: `tick/2`, never raising into the tick."
  @spec watch(Path.t()) :: :ok
  def watch(root) do
    tick(root)
  rescue
    error ->
      Logger.warning("host faults not read: " <> Exception.message(error))
      :ok
  end

  defp units_due?(root, now) do
    key = "host_faults_units_at:" <> root

    last =
      with %{value: v} <- Setting |> Ash.Query.filter(key == ^key) |> Ash.read_first!(),
           {:ok, at, _} <- DateTime.from_iso8601(v) do
        at
      else
        _ -> nil
      end

    due = is_nil(last) or DateTime.diff(now, last) >= @units_every_s

    if due,
      do: Ash.create!(Setting, %{key: key, value: DateTime.to_iso8601(now)}, action: :put)

    due
  end

  defp units(root, opts, now) do
    fleet = opts[:fleet] || default_fleet(root)
    read = opts[:units] || (&ssh_units/2)

    reads =
      for host <- fleet do
        results =
          for account <- host.accounts, do: {account, read.(host, account)}

        {host, results}
      end

    unreachable =
      for {host, results} <- reads,
          Enum.any?(results, &(elem(&1, 1) == :unreachable)),
          do: host.name

    faults =
      for {host, results} <- reads,
          {account, {:ok, failed}} <- results,
          unit <- failed,
          unit not in List.wrap(host[:ignore_units]),
          do: {"unit:#{host.name}:#{account.name}:#{unit}", host.name, account.name, unit}

    for {key, host, account, unit} <- faults do
      raise_once(root, key, now, @reopen_s, %{
        kind: "unit",
        reason: "#{unit} failed on #{host} for account #{account}",
        evidence:
          "ssh #{host} systemctl#{if account == "system", do: "", else: " --user"} --failed"
      })
    end

    for host <- unreachable do
      raise_once(root, "host_unreachable:#{host}", now, @reopen_s, %{
        kind: "host_unreachable",
        reason: "#{host} did not answer within #{@ssh_s} s",
        evidence: "ssh #{host}"
      })
    end

    keep_units = for {key, _, _, _} <- faults, do: key

    keep_hosts =
      for item <- Inbox.rows(root),
          is_binary(item.key),
          Enum.any?(unreachable, &String.starts_with?(item.key, "unit:#{&1}:")),
          do: item.key

    Inbox.close(root, "unit:", keep_units ++ keep_hosts)
    Inbox.close(root, "host_unreachable:", Enum.map(unreachable, &"host_unreachable:#{&1}"))
  end

  defp lander(root, opts, now) do
    land = (opts[:land] || (&land/1)).(root)
    limits = opts[:land_limits] || land_limits(root)
    window = max(limits.settle_s, limits.max_wait_s)
    repo = Path.basename(root)

    oldest =
      land.queue
      |> Enum.map(&{&1, age(&1, now)})
      |> Enum.max_by(&elem(&1, 1), fn -> nil end)

    key = "lander:#{repo}"

    case oldest do
      {entry, age} when age > window and is_nil(land.lander) ->
        raise_once(root, key, now, @reopen_s, %{
          kind: "lander",
          reason:
            "the land queue of #{repo} holds #{entry["branch"]} for #{age} s and no lander runs",
          evidence: "mix lagrange.land status"
        })

      _ ->
        Inbox.close(root, "lander:", [])
    end
  end

  defp age(entry, now) do
    case DateTime.from_iso8601(entry["queued"] || "") do
      {:ok, queued, _} -> DateTime.diff(now, queued)
      _ -> 1_000_000_000
    end
  end

  defp gates(root, opts) do
    status = opts[:gate_status] || (&gate_status/2)

    for %{run: run, repo: repo} <- (opts[:runs] || (&ledger_runs/1)).(root) do
      with {:ended, code, seat} <- status.(repo, run) do
        raise_once(root, "gate:#{run}", opts[:now] || DateTime.utc_now(), :forever, %{
          kind: "gate",
          reason: "check-host run #{run} of #{repo} ended with exit #{code} on seat #{seat}",
          evidence: "lagrange-lane-gate #{repo} status #{run}"
        })
      end
    end

    :ok
  end

  # An item of `key` opens unless one is open or one closed within `bound`
  # seconds (`:forever` for none ever closed).
  defp raise_once(root, key, now, bound, attrs) do
    rows = Item |> Ash.Query.for_read(:keyed, %{repo_root: root, key: key}) |> Ash.read!()

    recent =
      Enum.any?(rows, fn row ->
        row.closed_at &&
          (bound == :forever or DateTime.diff(now, row.closed_at) < bound)
      end)

    if not recent,
      do: Inbox.open(root, Map.merge(attrs, %{key: key, addressee: "orchestrator"}))

    :ok
  end

  defp default_fleet(root) do
    ignore =
      case Lagrange.Loop.HostProfile.load(root) do
        {:ok, profile} -> profile.ignore_units
        _ -> []
      end

    for host <- Lagrange.Loop.Hosts.list(root), is_binary(host["ssh"]) do
      %{
        name: host["name"],
        ssh: host["ssh"],
        accounts: [%{name: "system", user: false}],
        ignore_units: ignore
      }
    end
  end

  defp ssh_units(host, account) do
    command = "systemctl#{if account.user, do: " --user", else: ""} --failed --no-legend --plain"

    task =
      Task.async(fn ->
        Lagrange.Loop.Spawn.cmd(
          "ssh",
          ["-o", "BatchMode=yes", "-o", "ConnectTimeout=#{@ssh_s}", host.ssh, command],
          deadline: 60_000,
          stderr_to_stdout: true
        )
      end)

    case Task.yield(task, @ssh_s * 1000) || Task.shutdown(task) do
      {:ok, {out, 0}} ->
        {:ok, for(line <- String.split(out, "\n", trim: true), do: hd(String.split(line)))}

      _ ->
        :unreachable
    end
  end

  defp land(root), do: Gatehouse.OpenSpec.Land.status(root)

  defp land_limits(root) do
    s = Gatehouse.OpenSpec.Land.Train.settings(root)
    %{settle_s: s.settle_s, max_wait_s: s.max_wait_s}
  end

  defp ledger_runs(root) do
    for entry <-
          LedgerEntry |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!(),
        run = entry.data["gate_run"],
        is_binary(run),
        do: %{run: run, repo: Path.basename(root)}
  end

  @doc "The state of check-host run `run` of `repo` as `lagrange-lane-gate REPO status RUN` reports it."
  @spec gate_status(String.t(), String.t()) :: :running | {:ended, integer(), String.t()} | :error
  def gate_status(repo, run) do
    case Lagrange.Loop.Spawn.cmd("lagrange-lane-gate", [repo, "status", run],
           stderr_to_stdout: true,
           deadline: 60_000
         ) do
      {out, _} ->
        case Regex.run(~r/exit (\d+)/, out) do
          [_, code] -> {:ended, String.to_integer(code), seat(out)}
          _ -> :running
        end
    end
  rescue
    _ -> :error
  end

  defp seat(out) do
    case Regex.run(~r/seat (\d+)/, out) do
      [_, n] -> n
      _ -> "none"
    end
  end
end
