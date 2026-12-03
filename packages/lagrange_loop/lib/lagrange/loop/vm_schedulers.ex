defmodule Lagrange.Loop.VmSchedulers do
  @moduledoc """
  The env that puts a gate VM, its child VMs and the coder's own VMs on the
  seat's share of the cores (`coding-loop/FR-419`): `GATEHOUSE_SEATS`, the
  machine's limit of turns at once, and `ERL_AFLAGS` as `Gatehouse.Budget`
  builds it for one unit (`testing/FR-1284`). A heavy gate check on a host
  that bounds heavy runs (`GATEHOUSE_HOST_HEAVY_RUNS`, `testing/FR-1231`)
  holds one of that many host seats, so it gets that bound as its seats and
  no `+S`: the run and its test lanes divide the host's cores by the heavy
  runs. A value the loop's own environment already sets is kept, and
  `GATEHOUSE_VM_SCHEDULERS=off` there leaves `+S` out.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Budget
  alias Lagrange.Loop.Limits

  @doc """
  The `{name, value}` pairs to add to a gate check's or a turn's env.
  `opts`: `:loop_env` (the loop's environment as a map, default
  `System.get_env/0`), `:seats` (default `Limits.limit/0`), `:cpus`
  (default the online schedulers) and `:heavy` (the check is a heavy run).
  """
  @spec env(keyword()) :: [{String.t(), String.t()}]
  def env(opts \\ []) do
    current = Keyword.get_lazy(opts, :loop_env, &System.get_env/0)
    host = opts[:heavy] && host_runs(current)

    seats = fn -> Integer.to_string(host || seats(opts)) end
    current = Map.put_new_lazy(current, "GATEHOUSE_SEATS", seats)
    merge = Keyword.take(opts, [:cpus]) ++ if(host, do: [setting: :off], else: [])

    [
      {"GATEHOUSE_SEATS", current["GATEHOUSE_SEATS"]},
      {"ERL_AFLAGS", Budget.Schedulers.merge(current, merge)}
    ]
  end

  defp seats(opts), do: Keyword.get_lazy(opts, :seats, &Limits.limit/0)

  defp host_runs(current) do
    case Integer.parse(Map.get(current, "GATEHOUSE_HOST_HEAVY_RUNS", "")) do
      {n, ""} when n > 0 -> n
      _ -> nil
    end
  end
end
