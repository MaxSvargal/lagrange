defmodule Lagrange.Loop.HealthPass.Delivery do
  @moduledoc """
  The delivery check of the health pass (`coding-loop/FR-1915`): each Lagrange
  commit the host runs or pins, the commit of the last converge in the host's
  source record, the checkout the pass runs in and the git `lagrange` pin of each
  product root a watch ticks in, against that checkout's `origin/green`, which
  lagrange-health-probe.service fetches (`deployment/FR-2637`). A commit that green moved past over `delivery_lag_hours` ago, by the
  reflog of `origin/green`, else by green's committer time, is one
  `delivery:lag:WHAT` finding. `stamps/5` holds the lane-gate scripts of the host and
  its check hosts to the host's pin (`coding-loop/FR-2134`).
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Loop.{Git, Pin, Spawn}
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.Setting

  @green "refs/remotes/origin/green"

  @doc """
  The findings for the Lagrange checkout `root` (`nil`: none), with `source` the
  host's source record and `watched` the roots of the host's watches, at `now`
  under `limits[:delivery_lag_hours]`.
  """
  @spec findings(Path.t() | nil, Path.t(), [Path.t()], DateTime.t(), keyword()) :: [map()]
  def findings(nil, _source, _watched, _now, _limits), do: []

  def findings(root, source, watched, now, limits) do
    case Git.run(root, ["rev-parse", "--verify", "--quiet", @green <> "^{commit}"]) do
      {:ok, green} ->
        for {what, commit, from} <- deployed(root, source, watched),
            {:ok, made} <- [since(root, commit, green)],
            DateTime.diff(now, made) > limits[:delivery_lag_hours] * 3600 do
          finding(what, commit, from, green, made, limits)
        end

      {:error, _} ->
        []
    end
  end

  @doc "The deployed Lagrange commits of `root`, `source` and `watched`: `[{what, commit, where read}]`."
  @spec deployed(Path.t(), Path.t(), [Path.t()]) :: [{String.t(), String.t(), String.t()}]
  def deployed(root, source, watched) do
    stamp(source) ++ checkout(root) ++ pins(watched)
  end

  defp stamp(source) do
    case commit_line(source) do
      nil -> []
      commit -> [{"host:#{hostname()}", commit, source}]
    end
  end

  defp commit_line(path) do
    with {:ok, text} <- File.read(path),
         [_, commit] <- Regex.run(~r/^commit ([0-9a-f]{7,40})$/m, text) do
      commit
    else
      _ -> nil
    end
  end

  defp hostname do
    {:ok, host} = :inet.gethostname()
    to_string(host)
  end

  defp checkout(root) do
    case Git.run(root, ["rev-parse", "HEAD"]) do
      {:ok, head} -> [{"checkout:" <> Repository.name(root), head, root}]
      {:error, _} -> []
    end
  end

  defp pins(watched) do
    for root <- Enum.sort(Enum.uniq(watched)),
        lock = Path.join(root, "mix.lock"),
        {:ok, text} <- [File.read(lock)],
        pin = Pin.of(text),
        pin != nil,
        do: {"pin:" <> Path.basename(root), pin, lock}
  end

  # When green moved past `commit`: the time of the oldest of the newest entries of
  # green's reflog that `commit` lacks, else green's committer time; `:none` when
  # `commit` holds green or `root` does not know it.
  defp since(root, commit, green) do
    if lacks?(root, commit, green),
      do: {:ok, moved(root, commit) || committed(root, green)},
      else: :none
  end

  defp lacks?(root, commit, sha),
    do: match?({:error, {1, _}}, Git.run(root, ["merge-base", "--is-ancestor", sha, commit]))

  defp moved(root, commit) do
    with {:ok, text} <- Git.run(root, ["log", "-g", "--date=unix", "--format=%H %gd", @green]),
         [_ | _] = lacking <-
           text
           |> String.split("\n", trim: true)
           |> Enum.map(&String.split(&1, " ", parts: 2))
           |> Enum.take_while(fn [sha, _] -> lacks?(root, commit, sha) end),
         [_, at] <- List.last(lacking),
         [_, seconds] <- Regex.run(~r/@\{(\d+)\}/, at) do
      DateTime.from_unix!(String.to_integer(seconds))
    else
      _ -> nil
    end
  end

  defp committed(root, sha) do
    {:ok, seconds} = Git.run(root, ["log", "-1", "--format=%ct", sha])
    DateTime.from_unix!(String.to_integer(seconds))
  end

  @unread "stamp_unread:"
  @unread_passes 3

  @doc """
  The `delivery:stamp:HOST` findings: each lane-gate stamp that lacks the host's pin
  over `limits[:stamp_lag_hours]` after the pin moved. `stamps` holds `:file`, the
  host's own stamp (`nil`: no check), `:repo`, the host repository whose `mix.lock`
  holds the pin, else `source` does, `:hosts`, the check hosts read over `:ssh` with
  `:key`. A host that does not answer is a finding on its third unread pass in a row.
  """
  @spec stamps(Path.t() | nil, Path.t(), keyword(), DateTime.t(), keyword()) :: [map()]
  def stamps(root, source, stamps, now, limits) do
    if root && stamps[:file] do
      case locked(stamps[:repo]) || recorded(source) do
        nil ->
          Logger.warning("health: no Lagrange pin in #{inspect(stamps[:repo])} or #{source}")
          []

        {pin, moved, from} ->
          age = DateTime.diff(now, moved)

          if age > limits[:stamp_lag_hours] * 3600,
            do: lagging(root, stamps, pin, age, from),
            else: []
      end
    else
      []
    end
  end

  defp locked(nil), do: nil

  defp locked(repo) do
    with {:ok, lock} <- Git.run(repo, ["show", "HEAD:mix.lock"]),
         pin when pin != nil <- Pin.of(lock),
         {:ok, at} when at != "" <-
           Git.run(repo, ["log", "-1", "-S" <> pin, "--format=%ct", "--", "mix.lock"]) do
      {pin, DateTime.from_unix!(String.to_integer(at)), Path.join(repo, "mix.lock")}
    else
      _ -> nil
    end
  end

  defp recorded(source) do
    with pin when pin != nil <- commit_line(source),
         {:ok, %{mtime: at}} <- File.stat(source, time: :posix) do
      {pin, DateTime.from_unix!(at), source}
    end
  end

  defp lagging(root, stamps, pin, age, from) do
    own = {hostname(), commit_line(stamps[:file]) || "missing"}

    for {host, stamp} <- [own | Enum.map(stamps[:hosts] || [], &{&1, asked(&1, stamps)})],
        stamp != nil and not holds?(root, stamp, pin) do
      %{
        key: "delivery:stamp:" <> host,
        cause:
          "the gate scripts of #{host} are of Lagrange #{short(stamp)}, without the pin #{short(pin)} " <>
            "it took #{div(age, 60)} min ago",
        evidence: from,
        act: "converge the gate scripts of #{host}: `mix host.converge --tags lane_gate`"
      }
    end
  end

  # `converge.paths` is what `lagrange-self-converge` compares too: when none of it differs, that moves the source
  # record alone and the scripts keep the older stamp (`coding-loop/FR-12415`).
  defp holds?(root, stamp, pin) do
    match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", pin, stamp])) or
      same_roles?(root, stamp, pin)
  end

  defp same_roles?(root, stamp, pin) do
    with {:ok, text} <-
           File.read(Path.join(root, "packages/lagrange_host/priv/ansible/converge.paths")),
         [_ | _] = paths <- String.split(text, "\n", trim: true) do
      match?({:ok, _}, Git.run(root, ["diff", "--quiet", stamp, pin, "--" | paths]))
    else
      _ -> false
    end
  end

  defp short(stamp), do: String.slice(stamp, 0, 9)

  # The stamp the usage line of `host`'s lagrange-lane-gate names (`deployment/FR-1603`):
  # `nil` for a host unread on fewer than `@unread_passes` passes in a row.
  defp asked(host, stamps) do
    key = if stamps[:key], do: ["-i", stamps[:key]], else: []

    args =
      key ++ ["-n", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host, "lagrange-lane-gate"]

    {out, _} =
      Spawn.cmd(stamps[:ssh] || "ssh", args, stderr_to_stdout: true, deadline: 20_000)

    case Regex.run(~r/scripts of lagrange ([0-9a-f]{7,40})|no stamp at /, out) do
      nil -> unread(host, out)
      read -> read(host, Enum.at(read, 1, "missing"))
    end
  end

  defp read(host, stamp) do
    Setting
    |> Ash.Query.filter(key == ^(@unread <> host))
    |> Ash.bulk_destroy!(:destroy, %{}, return_errors?: true)

    stamp
  end

  defp unread(host, out) do
    last = out |> String.trim() |> String.split("\n") |> List.last()
    Logger.warning("health: the gate stamp of #{host} is unknown: #{last}")
    row = Ash.get!(Setting, @unread <> host, error?: false)
    passes = if row, do: String.to_integer(row.value) + 1, else: 1
    Ash.create!(Setting, %{key: @unread <> host, value: "#{passes}"}, action: :put)
    if passes >= @unread_passes, do: "unknown"
  end

  defp finding(what, commit, from, green, made, limits) do
    %{
      key: "delivery:lag:" <> what,
      cause:
        "#{what} runs Lagrange #{String.slice(commit, 0, 9)}, which is behind a green that moved past it at " <>
          "#{DateTime.to_iso8601(made)}, over #{limits[:delivery_lag_hours]} h; green is " <>
          String.slice(green, 0, 9),
      evidence: from,
      act: act(what)
    }
  end

  defp act("host:" <> host),
    do: "converge #{host} from green: `mix host.converge --host #{host}` (a person's act)"

  defp act("checkout:" <> _),
    do: "fast-forward the checkout to origin/green and restart its units"

  defp act("pin:" <> repo),
    do: "move #{repo}'s Lagrange pin to green: `mix lagrange.upgrade` in #{repo}, then land it"
end
