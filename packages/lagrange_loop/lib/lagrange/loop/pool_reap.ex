defmodule Lagrange.Loop.PoolReap do
  @moduledoc """
  Ends the processes a loop's turns started as a pool user
  (`coding-loop/FR-475`). A turn carries `LAGRANGE_LOOP_RUN`, the run id,
  so every descendant does; the reap runs `lagrange-as` for each pool user
  of the host profile and, as that user, signals the processes whose
  environment holds the run's tag: `TERM`, then `KILL` after the grace.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.HostProfile

  @helper "/usr/local/bin/lagrange-as"
  @grace 5

  @scan ~S"""
  tag="LAGRANGE_LOOP_RUN=$1"
  grace=$2
  pids=$(ps eww -U "$(id -u)" -o pid= -o command= |
    awk -v tag="$tag" -v me="$$" '$1 != me && index($0 " ", " " tag " ") { print $1 }')
  [ -n "$pids" ] || exit 0
  kill -TERM $pids 2>/dev/null
  n=0
  while [ "$n" -lt "$grace" ]; do
    alive=
    for p in $pids; do kill -0 "$p" 2>/dev/null && alive=1; done
    [ -z "$alive" ] && exit 0
    sleep 1
    n=$((n + 1))
  done
  kill -KILL $pids 2>/dev/null
  exit 0
  """

  @doc """
  Reaps `run` for every Unix user the profile's `accounts` name; returns
  `[{user, :ok | {:error, status}}]`. A refusal is returned, never raised.
  Options: `:sudo` (default `sudo`), `:helper`, `:grace` seconds.
  """
  @spec run(HostProfile.t() | nil, String.t(), keyword()) :: [
          {String.t(), :ok | {:error, term()}}
        ]
  def run(profile, run, opts \\ []) do
    sudo = Keyword.get(opts, :sudo, "sudo")
    helper = Keyword.get(opts, :helper, @helper)
    grace = Keyword.get(opts, :grace, @grace)

    for user <- users(profile) do
      args = ["-n", helper, user, "sh", "-c", @scan, "sh", run, to_string(grace)]

      case Lagrange.Loop.Spawn.cmd(sudo, args, stderr_to_stdout: true, deadline: 300_000) do
        {_, 0} -> {user, :ok}
        {out, status} -> {user, {:error, {status, String.trim(out)}}}
      end
    end
  end

  defp users(%HostProfile{accounts: accounts}) do
    accounts |> Enum.map(&Map.get(&1, :user)) |> Enum.reject(&is_nil/1) |> Enum.uniq()
  end

  defp users(_profile), do: []
end
