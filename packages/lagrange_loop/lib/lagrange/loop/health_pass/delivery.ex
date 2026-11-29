defmodule Lagrange.Loop.HealthPass.Delivery do
  @moduledoc """
  The delivery check of the health pass (`coding-loop/FR-1915`): each Lagrange
  commit the host runs or pins, the commit of the last converge in the host's
  source record, the checkout the pass runs in and the git `lagrange` pin of each
  product root a watch ticks in, against that checkout's `origin/green`, fetched
  first. A commit that green moved past over `delivery_lag_hours` ago, by the
  reflog of `origin/green`, else by green's committer time, is one
  `delivery:lag:WHAT` finding.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Pin}
  alias Lagrange.Loop.Steward.Repository

  @green "refs/remotes/origin/green"

  @doc """
  The findings for the Lagrange checkout `root` (`nil`: none), with `source` the
  host's source record and `watched` the roots of the host's watches, at `now`
  under `limits[:delivery_lag_hours]`.
  """
  @spec findings(Path.t() | nil, Path.t(), [Path.t()], DateTime.t(), keyword()) :: [map()]
  def findings(nil, _source, _watched, _now, _limits), do: []

  def findings(root, source, watched, now, limits) do
    Git.run(root, ["fetch", "--quiet", "origin", "+refs/heads/green:" <> @green])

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
    with {:ok, text} <- File.read(source),
         [_, commit] <- Regex.run(~r/^commit ([0-9a-f]{7,40})$/m, text) do
      {:ok, host} = :inet.gethostname()
      [{"host:#{host}", commit, source}]
    else
      _ -> []
    end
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
