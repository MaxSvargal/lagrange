defmodule Lagrange.Storage.Backend.Local do
  @moduledoc """
  A workspace on this host's disk (`sandbox/FR-1558/S2`): the `File` and
  `System.cmd` calls the storage seam made before it had backends. A
  gateway's workspace service answers with this module too, so a remote
  answer equals a local one (`sandbox/FR-1559/S1`).
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Storage.Backend

  alias Lagrange.Storage.Repository

  @watch_interval_ms 250
  @unwatched [".git", "_build", "deps", "node_modules"]

  @impl true
  def call(_at, {:read, root, rel}), do: File.read(at(root, rel))

  def call(_at, {:read_many, root, rels}),
    do: Map.new(rels, fn rel -> {rel, File.read(at(root, rel))} end)

  def call(_at, {:write, root, rel, bytes, mode}), do: write(at(root, rel), bytes, mode)

  def call(_at, {:write_many, root, entries}) do
    Enum.reduce_while(entries, :ok, fn entry, :ok ->
      {rel, content, mode, mtime} = with_mtime(entry)
      path = at(root, rel)

      with :ok <- File.mkdir_p(Path.dirname(path)),
           :ok <- put(path, content, mode),
           :ok <- stamp(path, content, mtime) do
        {:cont, :ok}
      else
        {:error, reason} -> {:halt, {:error, {rel, reason}}}
      end
    end)
  end

  def call(_at, {:set_aside, root, date}) do
    aside = free_name(root <> ".moved-" <> date, 1)

    with :ok <- File.rename(root, aside), do: {:ok, aside}
  end

  def call(_at, {:append, root, rel, bytes}), do: File.write(at(root, rel), bytes, [:append])
  def call(_at, {:mkdir_p, root, rel}), do: File.mkdir_p(at(root, rel))
  def call(_at, {:rm, root, rel}), do: File.rm(at(root, rel))
  def call(_at, {:rm_rf, root, rel}), do: File.rm_rf(at(root, rel))
  def call(_at, {:rename, root, from, to}), do: File.rename(at(root, from), at(root, to))
  def call(_at, {:lstat, root, rel}), do: File.lstat(at(root, rel))
  def call(_at, {:ls, root, rel}), do: File.ls(at(root, rel))

  def call(_at, {:tree, root, rel, opts}) do
    base = at(root, rel)
    skip = Keyword.get(opts, :skip, [])
    targets? = Keyword.get(opts, :targets, false)

    case File.lstat(base) do
      {:ok, %File.Stat{type: :directory}} ->
        {:ok, base |> walk("", skip, targets?) |> Enum.sort_by(& &1.path)}

      {:ok, _} ->
        {:error, :enotdir}

      {:error, _} = error ->
        error
    end
  end

  def call(_at, {:git, root, rel, args, env}), do: Repository.run_git(at(root, rel), args, env)

  def call(at, {:run, _root, _argv, _opts} = request), do: stream(at, request, nil)

  def call(_at, {:manifest, root}) do
    with {:ok, entries} <- call(nil, {:tree, root, "", []}) do
      entries
      |> Enum.filter(&(&1.type in [:regular, :symlink]))
      |> Enum.reduce_while({:ok, []}, fn entry, {:ok, lines} ->
        case digest(root, entry) do
          {:ok, hash} ->
            line = "#{entry.path}\t#{entry.size}\t#{Integer.to_string(entry.mode, 8)}\t#{hash}"
            {:cont, {:ok, [line | lines]}}

          {:error, reason} ->
            {:halt, {:error, {:unreadable, entry.path, reason}}}
        end
      end)
      |> case do
        {:ok, lines} -> {:ok, Enum.reverse(lines)}
        unreadable -> unreadable
      end
    end
  end

  @impl true
  def watch(_at, root, subscriber) do
    pid =
      spawn_link(fn ->
        Process.flag(:trap_exit, true)
        poll(root, subscriber, snapshot(root))
      end)

    {:ok, pid}
  end

  defp poll(root, subscriber, before) do
    receive do
      :unwatch -> :ok
      {:EXIT, _from, _reason} -> :ok
    after
      @watch_interval_ms ->
        now = snapshot(root)
        for rel <- changes(before, now), do: send(subscriber, file_event(root, rel))
        poll(root, subscriber, now)
    end
  end

  @doc false
  def file_event(root, rel), do: {:file_event, self(), {Path.join(root, rel), [:modified]}}

  @doc false
  def watch_interval_ms, do: @watch_interval_ms

  @doc "The files of the workspace at `root` with their size, time and mode, keyed by path."
  @spec snapshot(String.t()) :: %{String.t() => tuple()}
  def snapshot(root) do
    case call(nil, {:tree, root, "", skip: @unwatched}) do
      {:ok, entries} ->
        Map.new(
          for %{type: type} = e <- entries,
              type != :directory,
              do: {e.path, {e.size, e.mtime, e.mode}}
        )

      {:error, _} ->
        %{}
    end
  end

  @doc "The paths added, removed or changed between two snapshots, sorted."
  @spec changes(map(), map()) :: [String.t()]
  def changes(before, now) do
    removed = for {path, _} <- before, not Map.has_key?(now, path), do: path
    touched = for {path, stat} <- now, Map.get(before, path) != stat, do: path
    Enum.sort(removed ++ touched)
  end

  @impl true
  def start(_at, {:run, root, [executable | args], opts}, owner) do
    with {:ok, program} <- executable(executable) do
      Lagrange.Storage.Backend.Runner.start(
        program,
        args,
        Keyword.put(opts, :dir, at(root, Keyword.get(opts, :cd, ""))),
        owner
      )
    end
  end

  @impl true
  def stream(_at, {:run, root, [executable | args], opts}, on_output) do
    with {:ok, program} <- executable(executable) do
      port =
        Port.open({:spawn_executable, program}, [
          :binary,
          :exit_status,
          :stderr_to_stdout,
          :use_stdio,
          :hide,
          args: args,
          cd: at(root, Keyword.get(opts, :cd, "")),
          env: port_env(Keyword.get(opts, :env, []))
        ])

      collect(port, on_output, [], Keyword.get(opts, :timeout, :infinity))
    end
  end

  defp collect(port, on_output, acc, timeout) do
    receive do
      {^port, {:data, chunk}} when is_function(on_output, 1) ->
        on_output.(chunk)
        collect(port, on_output, acc, timeout)

      {^port, {:data, chunk}} ->
        collect(port, on_output, [acc | chunk], timeout)

      {^port, {:exit_status, status}} ->
        {:ok, %{status: status, output: IO.iodata_to_binary(acc)}}
    after
      timeout ->
        Port.close(port)
        {:error, :timeout}
    end
  end

  defp executable(name) do
    cond do
      Path.type(name) == :absolute -> {:ok, name}
      found = System.find_executable(name) -> {:ok, found}
      true -> {:error, {:executable_not_found, name}}
    end
  end

  defp port_env(env) do
    Enum.map(env, fn
      {name, nil} -> {String.to_charlist(name), false}
      {name, value} -> {String.to_charlist(name), String.to_charlist(value)}
    end)
  end

  @doc """
  The `<workspace>.moved-<YYYY-MM-DD>` copies a move left under `tenants_root`
  dated more than `days` days before `today`, sorted; removed first when
  `remove?` (`sandbox/FR-1561`).
  """
  @spec moved_copies(String.t(), non_neg_integer(), Date.t(), boolean()) ::
          {:ok, [String.t()]} | {:error, {String.t(), term()}}
  def moved_copies(tenants_root, days, today, remove?) do
    copies =
      tenants_root
      |> Path.join("*/workspaces/*.moved-*")
      |> Path.wildcard(match_dot: true)
      |> Enum.filter(&older?(&1, days, today))
      |> Enum.sort()

    if remove? do
      Enum.reduce_while(copies, {:ok, copies}, fn copy, ok ->
        case File.rm_rf(copy) do
          {:ok, _} -> {:cont, ok}
          {:error, reason, _file} -> {:halt, {:error, {copy, reason}}}
        end
      end)
    else
      {:ok, copies}
    end
  end

  defp older?(path, days, today) do
    dated = path |> String.split(".moved-") |> List.last() |> String.slice(0, 10)

    case Date.from_iso8601(dated) do
      {:ok, moved} -> Date.diff(today, moved) > days
      {:error, _} -> false
    end
  end

  defp free_name(base, n) do
    name = if n == 1, do: base, else: "#{base}.#{n}"
    if match?({:error, :enoent}, File.lstat(name)), do: name, else: free_name(base, n + 1)
  end

  defp with_mtime({rel, content, mode}), do: {rel, content, mode, nil}
  defp with_mtime({_rel, _content, _mode, _mtime} = entry), do: entry

  defp put(path, :directory, mode) do
    with :ok <- File.mkdir_p(path), do: if(mode, do: File.chmod(path, mode), else: :ok)
  end

  defp put(path, {:symlink, target}, _mode) do
    _ = File.rm(path)
    File.ln_s(target, path)
  end

  defp put(path, bytes, mode), do: write(path, bytes, mode)

  defp stamp(_path, _content, nil), do: :ok
  defp stamp(_path, {:symlink, _target}, _mtime), do: :ok
  defp stamp(path, _content, mtime), do: File.touch(path, mtime)

  defp write(path, bytes, nil), do: File.write(path, bytes)

  defp write(path, bytes, mode) do
    # Owner-only while the bytes land, so a secret is never readable by others,
    # and a read-only mode is set only once they are written.
    with :ok <- File.touch(path),
         :ok <- File.chmod(path, 0o600),
         :ok <- File.write(path, bytes) do
      File.chmod(path, mode)
    end
  end

  defp walk(base, prefix, skip, targets?) do
    case File.ls(Path.join(base, prefix)) do
      {:ok, names} ->
        Enum.flat_map(names, fn name ->
          relative = if prefix == "", do: name, else: Path.join(prefix, name)

          case File.lstat(Path.join(base, relative), time: :posix) do
            {:ok, %File.Stat{type: :directory} = stat} ->
              entry = entry(relative, stat)
              if name in skip, do: [entry], else: [entry | walk(base, relative, skip, targets?)]

            {:ok, %File.Stat{type: :symlink} = stat} when targets? ->
              {:ok, target} = File.read_link(Path.join(base, relative))
              [Map.put(entry(relative, stat), :target, target)]

            {:ok, stat} ->
              [entry(relative, stat)]

            {:error, _} ->
              []
          end
        end)

      {:error, _} ->
        []
    end
  end

  defp entry(path, %File.Stat{} = stat) do
    %{
      path: path,
      type: if(stat.type in [:regular, :directory, :symlink], do: stat.type, else: :other),
      size: stat.size,
      mtime: stat.mtime,
      mode: Bitwise.band(stat.mode, 0o7777)
    }
  end

  defp digest(root, %{type: :symlink, path: path}) do
    with {:ok, target} <- File.read_link(Path.join(root, path)) do
      {:ok, :crypto.hash(:sha256, target) |> Base.encode16(case: :lower)}
    end
  end

  defp digest(root, %{path: path}) do
    File.open(Path.join(root, path), [:read, :binary], fn device ->
      device
      |> IO.binstream(65_536)
      |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
      |> :crypto.hash_final()
      |> Base.encode16(case: :lower)
    end)
  end

  defp at(root, ""), do: root
  defp at(root, rel), do: Path.join(root, rel)
end
