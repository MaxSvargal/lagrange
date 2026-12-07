defmodule Lagrange.ModelAccess.Cli.Host do
  @moduledoc """
  What the delegated CLI's launch asks of this host rather than of a
  workspace: the toolchain it may be granted, the cgroup delegation, stale
  bridge directories and the termination of a wrapper port. Reached through
  `Lagrange.ModelAccess.Cli.Launch`, which documents the launch.
  """
  @moduledoc tier: :internal

  @uid_placeholder "{uid}"

  @toolchain_candidates ["/var/db/xcode_select_link", "/Library/Developer/CommandLineTools"]

  @doc "Opens the wrapper port with the options of `Lagrange.ModelAccess.Cli.Launch.port_options/3`."
  @spec open(keyword()) :: port()
  def open(port_options),
    do: Port.open({:spawn_executable, MuonTrap.Port.muontrap_path()}, port_options)

  @doc "The host-toolchain candidates, in order."
  @spec toolchain_candidates() :: [String.t()]
  def toolchain_candidates, do: @toolchain_candidates

  @doc """
  Substitutes `#{@uid_placeholder}` in each template with the owner of
  `permit_path`.

  Separate from `permit_extra_subpaths/1` so the substitution can be driven
  with any template list, independent of the build's.
  """
  @spec expand_permit_subpaths([String.t()], String.t()) :: [String.t()]
  def expand_permit_subpaths([], _permit_path), do: []

  def expand_permit_subpaths(templates, permit_path)
      when is_list(templates) and is_binary(permit_path) do
    uid = permit_path |> File.stat!() |> Map.fetch!(:uid) |> Integer.to_string()
    Enum.map(templates, &String.replace(&1, @uid_placeholder, uid))
  end

  @doc """
  The host toolchain a confined child may be given, or why it may not have one.

  Returns `{:ok, dir}` for the narrowest directory that carries the tools,
  `{:error, {:writable, dir}}` when the only one offered could be rewritten by
  the run's identity (a host to fix), and `{:error, :no_toolchain}` when none
  is offered (most hosts).

  A candidate is resolved to its real path, then kept only if its `usr/bin`
  holds regular files (a shape check, not `:os.type()`) and it is owned by
  another identity with no group or other write bit. The grant is read and
  write, so a writable toolchain would let a run replace `git` for every later
  run and the operator's shell; it is refused.
  """
  @spec host_toolchain(String.t(), [String.t()]) ::
          {:ok, String.t()} | {:error, :no_toolchain | {:writable, String.t()}}
  def host_toolchain(permit_path, candidates \\ @toolchain_candidates)
      when is_binary(permit_path) and is_list(candidates) do
    case run_uid(permit_path) do
      {:ok, uid} -> choose_toolchain(candidates, uid)
      :error -> {:error, :no_toolchain}
    end
  end

  @doc """
  The same answer without a permit path, for `unmet_guarantees/0`.

  The identity is the owner of this VM user's home, which is who creates every
  permit path. If it cannot be read, reports no toolchain.
  """
  @spec host_toolchain() :: {:ok, String.t()} | {:error, :no_toolchain | {:writable, String.t()}}
  def host_toolchain do
    case System.user_home() do
      home when is_binary(home) -> host_toolchain(home)
      _ -> {:error, :no_toolchain}
    end
  end

  @doc """
  The toolchain grant `confinement_opts/3` appends: `[]` or the toolchain
  directory itself, never a parent.
  """
  @spec toolchain_grants(String.t(), [String.t()]) :: [String.t()]
  def toolchain_grants(permit_path, candidates \\ @toolchain_candidates) do
    case host_toolchain(permit_path, candidates) do
      {:ok, dir} -> [dir]
      {:error, _reason} -> []
    end
  end

  defp run_uid(path) do
    case File.stat(path) do
      {:ok, %File.Stat{uid: uid}} -> {:ok, uid}
      {:error, _reason} -> :error
    end
  end

  defp choose_toolchain(candidates, uid) do
    usable =
      candidates
      |> Enum.map(&real_path/1)
      |> Enum.filter(&carries_toolchain?/1)

    case Enum.find(usable, &owned_by_another?(&1, uid)) do
      nil -> refusal(usable)
      dir -> {:ok, dir}
    end
  end

  defp refusal([refused | _rest]), do: {:error, {:writable, refused}}
  defp refusal([]), do: {:error, :no_toolchain}

  # ⚠️ `resolve_executable/1` does not re-resolve a link's absolute target, so a
  # link into `/var` or `/tmp` stays unresolved after one pass.
  @doc false
  def real_path(path, hops \\ 32)
  def real_path(path, 0), do: path

  def real_path(path, hops) do
    case path |> Path.expand() |> ExSandbox.Hardening.Confinement.resolve_executable() do
      ^path -> path
      resolved -> real_path(resolved, hops - 1)
    end
  end

  defp carries_toolchain?(dir) do
    bin = Path.join(dir, "usr/bin")

    case File.ls(bin) do
      {:ok, entries} -> Enum.any?(entries, &File.regular?(Path.join(bin, &1)))
      {:error, _reason} -> false
    end
  end

  defp owned_by_another?(dir, uid) do
    case File.stat(dir) do
      {:ok, %File.Stat{uid: owner, mode: mode}} ->
        owner != uid and Bitwise.band(mode, 0o022) == 0

      {:error, _reason} ->
        false
    end
  end

  # A bridge shell killed by SIGTERM skips its EXIT trap, so a cancelled narrowed
  # launch leaves its empty socket directory. A live bridge has its socket in
  # the directory within 2 s of making it; past this age an empty one has none.
  @stale_bridge_dir_seconds 60

  @doc """
  Removes each empty `ex_sandbox-*` directory under `tmp_dir` older than a
  minute: what cancelled narrowed launches left. A non-empty one, a recent one
  or one this account may not remove is kept.
  """
  @spec sweep_bridge_dirs(String.t() | nil, integer()) :: :ok
  def sweep_bridge_dirs(tmp_dir, now \\ System.os_time(:second))
  def sweep_bridge_dirs(nil, _now), do: :ok

  def sweep_bridge_dirs(tmp_dir, now) do
    cutoff = now - @stale_bridge_dir_seconds

    for dir <- Path.wildcard(Path.join(tmp_dir, "ex_sandbox-*")),
        match?(
          {:ok, %File.Stat{type: :directory, mtime: mtime}} when mtime < cutoff,
          File.lstat(dir, time: :posix)
        ) do
      File.rmdir(dir)
    end

    :ok
  end

  # ⚠️ Usable only if the parent delegates the controllers (cgroup v2 enables
  # them per level). Answers false rather than raising, so the launch proceeds
  # without reaping, reported by `unmet_guarantees/0`.
  @doc false
  def controllers_delegated?(base, cgroup_config) do
    required = cgroup_config |> Map.keys() |> Enum.map(&controller_for/1) |> Enum.uniq()

    available =
      Path.join(["/sys/fs/cgroup", base, "cgroup.controllers"])
      |> File.read()
      |> case do
        {:ok, contents} -> String.split(contents)
        _ -> parent_controllers(base)
      end

    Enum.all?(required, &(&1 in available))
  end

  defp parent_controllers(base) do
    Path.join(["/sys/fs/cgroup", base])
    |> Path.dirname()
    |> Path.join("cgroup.subtree_control")
    |> File.read()
    |> case do
      {:ok, contents} -> String.split(contents)
      _ -> []
    end
  end

  defp controller_for(:pids_max), do: "pids"
  defp controller_for(key), do: key |> to_string() |> String.split("_") |> hd()

  @doc """
  Terminates a launched wrapper port, escalating rather than waiting unbounded.

  Same rule as the `ex_sandbox` node launcher's termination: graceful first,
  escalate on a deadline, never block forever.

  Closing the port sends stdin EOF, on which the wrapper runs SIGTERM, then
  SIGKILL after `delay_to_sigkill`. If the close does not finish within
  `timeout`, the wrapper is SIGKILLed.

  Idempotent: returns `:ok` for an already-closed port.
  """
  @spec terminate(port() | pid(), timeout()) :: :ok
  def terminate(handle, timeout \\ 5_000)

  def terminate(runner, _timeout) when is_pid(runner) do
    send(runner, :terminate)
    :ok
  end

  def terminate(port, timeout) when is_port(port) do
    with {:connected, _pid} <- Port.info(port, :connected) do
      os_pid = os_pid(port)

      # ⚠️ `Port.close/1` can block, so it runs in an abandonable task: a wedged
      # wrapper must not hang the cancellation.
      closer =
        Task.async(fn ->
          try do
            Port.close(port)
          rescue
            ArgumentError -> :ok
          end
        end)

      case Task.yield(closer, timeout) do
        {:ok, _} ->
          :ok

        nil ->
          Task.shutdown(closer, :brutal_kill)
          kill_os_process(os_pid)
      end
    end

    :ok
  end

  defp os_pid(port) do
    case Port.info(port, :os_pid) do
      {:os_pid, pid} -> pid
      nil -> nil
    end
  end

  defp kill_os_process(nil), do: :ok

  defp kill_os_process(os_pid) do
    # ⚠️ Last resort. Without cgroups the harness's children survive this; see
    # `unmet_guarantees/0`.
    System.cmd("kill", ["-KILL", to_string(os_pid)], stderr_to_stdout: true)
    :ok
  rescue
    _ -> :ok
  end
end
