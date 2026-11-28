defmodule Lagrange.Loop.Gate.Bundle do
  @moduledoc """
  A routed gate sent whole (`coding-loop/FR-764`, design D1): the worktree's
  tree committed outside every branch, bundled over the newest base the
  seat's mirror holds by `Gatehouse.GateSlot.Offload`, and piped to the
  seat's `lagrange-lane-gate REPO GATE` by `Gatehouse.HeavyRun.Remote.follow/3`.
  Only `git` and `ssh` run here, so the seat fetches, compiles and checks.
  The offload's git runs in the VM's working directory, so one pack at a
  time sets it to the worktree.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Remote

  @doc "The seat's output and exit for `gate` on the tree of `dir`, or `{:error, reason}`."
  @spec send(Remote.seat(), Path.t(), String.t()) ::
          {String.t(), integer()} | {:error, String.t()}
  def send(seat, dir, gate) do
    with {:ok, bundle} <- pack(seat, dir) do
      try do
        {status, lines} = quiet(fn -> Remote.follow(seat, [gate], bundle) end)
        {Enum.join(lines, "\n"), status}
      after
        File.rm(bundle)
      end
    end
  end

  defp pack(seat, dir) do
    offload = offload()

    :global.trans({{__MODULE__, :cwd}, self()}, fn ->
      File.cd!(dir, fn ->
        with {:ok, _tree, commit} <- apply(offload, :snapshot, []),
             {:ok, base} <- apply(offload, :base, [seat.remote]),
             do: apply(offload, :bundle, [base, commit])
      end)
    end)
  end

  defp quiet(fun) do
    {:ok, io} = StringIO.open("")
    leader = Process.group_leader()
    Process.group_leader(self(), io)

    try do
      fun.()
    after
      Process.group_leader(self(), leader)
      StringIO.close(io)
    end
  end

  defp offload do
    module = Gatehouse.GateSlot.Offload

    unless Code.ensure_loaded?(module) do
      Code.put_compiler_option(:ignore_module_conflict, true)
      Code.require_file(gate_slot())
    end

    module
  end

  defp gate_slot, do: Path.join(to_string(:code.priv_dir(:gatehouse)), "mix/gate_slot.exs")
end
