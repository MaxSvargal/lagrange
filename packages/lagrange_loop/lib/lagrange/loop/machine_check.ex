defmodule Lagrange.Loop.MachineCheck do
  @moduledoc """
  The machine causes the runner reads itself before it asks for a decision
  (`coding-loop/FR-2061`): a slot whose git dependencies are off its
  `mix.lock`, a slot another account owns, a disk under its floor, and a gate
  stopped at its wall time on a loaded host. `Lagrange.Loop.MachineParks` reads
  the host's two again before a retry (`coding-loop/FR-2062`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{LoadAdmission, Slot, SlotDeps}

  require Logger

  @slot ~w(deps_behind_lock slot_owner)
  @host ~w(disk_floor host_load)

  @typedoc """
  The host a check reads: `:per_core` the load bound, `:reading` a function
  giving `Lagrange.Loop.HostProfile.reading/0`, `:wall_time` whether the gate
  ended on its wall time, `:uid` the account the slot belongs to (this one).
  """
  @type host :: %{
          required(:per_core) => number() | nil,
          required(:reading) => (-> map()),
          optional(:wall_time) => boolean(),
          optional(:uid) => String.t()
        }

  @doc "The kinds of a machine park this module names, in the order they are read."
  @spec kinds() :: [String.t()]
  def kinds, do: @slot ++ @host

  @doc "The first failing check of `slot` on `host`; one that raises counts as passing."
  @spec run(Path.t(), host()) :: :ok | {:fail, String.t(), String.t()}
  def run(slot, host) do
    kinds = if host[:wall_time], do: kinds(), else: kinds() -- ["host_load"]

    Enum.find_value(kinds, :ok, fn kind ->
      if evidence = failing(kind, slot, host), do: {:fail, kind, evidence}
    end)
  end

  @doc """
  What keeps a run parked with `kind` from a retry on `host` now, or nil. The
  slot's kinds keep none: the retry starts on a rebuilt slot.
  """
  @spec waiting(String.t(), Path.t(), host()) :: String.t() | nil
  def waiting(kind, root, host) when kind in @host, do: failing(kind, root, host)
  def waiting(_kind, _root, _host), do: nil

  defp failing(kind, slot, host) do
    read(kind, slot, host)
  rescue
    error ->
      Logger.warning("machine check #{kind} of #{slot} did not run: #{Exception.message(error)}")
      nil
  end

  defp read("deps_behind_lock", slot, _host) do
    with [_ | _] = behind <- SlotDeps.behind(slot) do
      Enum.map_join(
        behind,
        "; ",
        &"deps/#{&1.name} holds #{&1.from || "nothing"}, mix.lock names #{&1.to}"
      )
    else
      [] -> nil
    end
  end

  defp read("slot_owner", slot, host) do
    uid = host[:uid] || Slot.uid()

    Enum.find_value(["deps", "_build"], fn top ->
      Enum.find_value(level(Path.join(slot, top)), fn path ->
        with {:ok, %{uid: owner} = stat} <- File.lstat(path),
             true <- Integer.to_string(owner) != uid,
             false <- shared_directory?(stat),
             do: "#{path} is owned by uid #{owner}, the run is uid #{uid}",
             else: (_ -> nil)
      end)
    end)
  end

  defp read("disk_floor", slot, _host) do
    with {:environment, :disk, line} <- Gatehouse.Disk.status(:precommit, root: slot),
         do: line,
         else: (_ -> nil)
  end

  defp read("host_load", _slot, host) do
    with per_core when is_number(per_core) <- host.per_core,
         %{over: true} = measured <- LoadAdmission.measure(per_core, host.reading.()) do
      "the host's one-minute load is #{Float.round(measured.load / 1, 1)}, over its bound of " <>
        "#{Float.round(measured.bound / 1, 1)}"
    else
      _ -> nil
    end
  end

  # A directory the group may write holds this account's files whoever made it; `Slot.own/2`
  # replaces files, so a fault on such a directory would never lift.
  defp shared_directory?(%{type: type, mode: mode}),
    do: type == :directory and Bitwise.band(mode, 0o020) != 0

  # A `deps` that links into the shared cache is another account's by design, as a
  # coder's own `_build/as-USER` is.
  defp level(dir) do
    case File.lstat(dir) do
      {:ok, %{type: :directory}} ->
        names = dir |> File.ls!() |> Enum.reject(&String.starts_with?(&1, "as-"))
        [dir | Enum.map(names, &Path.join(dir, &1))]

      _ ->
        []
    end
  end
end
