defmodule Lagrange.Loop.VmSchedulers do
  @moduledoc """
  The env that puts a gate VM, its child VMs and the coder's own VMs on the
  seat's share of the cores (`coding-loop/FR-419`): `GATEHOUSE_SEATS`, the
  machine's limit of turns at once, and `ERL_AFLAGS` as `Gatehouse.Budget`
  builds it for one unit (`testing/FR-1284`). A value the loop's own
  environment already sets is kept, and `GATEHOUSE_VM_SCHEDULERS=off` there
  leaves `+S` out.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Budget
  alias Lagrange.Loop.Limits

  @doc """
  The `{name, value}` pairs to add to a gate check's or a turn's env.
  `opts`: `:loop_env` (the loop's environment as a map, default
  `System.get_env/0`), `:seats` (default `Limits.limit/0`) and `:cpus`
  (default the online schedulers).
  """
  @spec env(keyword()) :: [{String.t(), String.t()}]
  def env(opts \\ []) do
    current = Keyword.get_lazy(opts, :loop_env, &System.get_env/0)

    current =
      if Map.has_key?(current, "GATEHOUSE_SEATS"),
        do: current,
        else: Map.put(current, "GATEHOUSE_SEATS", Integer.to_string(seats(opts)))

    [
      {"GATEHOUSE_SEATS", current["GATEHOUSE_SEATS"]},
      {"ERL_AFLAGS", Budget.Schedulers.merge(current, Keyword.take(opts, [:cpus]))}
    ]
  end

  defp seats(opts), do: Keyword.get_lazy(opts, :seats, &Limits.limit/0)
end
