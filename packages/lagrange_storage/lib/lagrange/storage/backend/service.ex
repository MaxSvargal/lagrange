defmodule Lagrange.Storage.Backend.Service do
  @moduledoc """
  The gateway's workspace service (`sandbox/FR-1559`, design D2): answers the
  verbs of `Lagrange.Storage.Backend` for the workspaces on this gateway's
  disk, one framed request per round trip, through
  `Lagrange.Storage.Backend.Local`. The launcher's `connect workspace` target
  relays the platform's link to its socket.

  Every request names a workspace root under the tenants root and a path
  inside it; a path that leaves the root, by `..`, by being absolute, or
  through a symlink that points outside, is refused before anything is read
  or written (`sandbox/FR-1559/S3`).

  Frames are 4-byte length-prefixed `:erlang.term_to_binary/1` terms:
  `{ref, request}` in, `{ref, answer}` out; a `:run` also sends
  `{ref, {:output, chunk}}` before its answer, and a `watch(on)` sends
  `{ref, {:changed, paths}}` for each interval with changes until `watch(off)`.
  """
  @moduledoc tier: :internal

  use GenServer

  alias Lagrange.Storage.Backend.Local

  @symlink_hops 8

  @doc "Starts the service on the unix socket `path` for the workspaces under `tenants_root`."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, Keyword.take(opts, [:name]))

  @doc """
  Answers one request for the workspaces under `tenants_root`, or refuses it
  naming the path. `on_output` receives a `:run`'s output as it arrives.
  """
  @spec handle(String.t(), Lagrange.Storage.Backend.request(), (binary() -> any()) | nil) ::
          term()
  def handle(tenants_root, request, on_output \\ nil)

  def handle(tenants_root, {:moved_copies, days, today, remove?}, _on_output)
      when is_integer(days) and days >= 0 and is_binary(today) and is_boolean(remove?) do
    with {:ok, date} <- Date.from_iso8601(today) do
      Local.moved_copies(Path.expand(tenants_root), days, date, remove?)
    end
  end

  def handle(tenants_root, request, on_output) do
    with {:ok, request} <- confine(Path.expand(tenants_root), request) do
      case request do
        {:run, _root, _argv, _opts} when is_function(on_output, 1) ->
          Local.stream(nil, request, on_output)

        request ->
          Local.call(nil, request)
      end
    end
  end

  @doc "Resolves `rel` inside `root`, following symlinks, or refuses it naming `rel`."
  @spec inside(String.t(), String.t()) ::
          {:ok, String.t()} | {:error, {:path_escapes_workspace, [String.t()]}}
  def inside(root, ""), do: {:ok, root}

  def inside(root, rel) when is_binary(rel) do
    with :relative <- Path.type(rel),
         {:ok, segments} <- collapse(Path.split(rel), []),
         {:ok, resolved} <- resolve(root, root, segments) do
      {:ok, resolved}
    else
      _ -> {:error, {:path_escapes_workspace, [rel]}}
    end
  end

  def inside(_root, rel), do: {:error, {:path_escapes_workspace, [inspect(rel)]}}

  defp collapse([], kept), do: {:ok, Enum.reverse(kept)}
  defp collapse(["." | rest], kept), do: collapse(rest, kept)
  defp collapse([".." | _rest], []), do: :error
  defp collapse([".." | rest], [_ | kept]), do: collapse(rest, kept)
  defp collapse([segment | rest], kept), do: collapse(rest, [segment | kept])

  defp resolve(_root, at, []), do: {:ok, at}

  defp resolve(root, at, [segment | rest]) do
    with {:ok, next} <- follow(root, Path.join(at, segment), @symlink_hops) do
      resolve(root, next, rest)
    end
  end

  defp follow(_root, _path, 0), do: :error

  defp follow(root, path, hops) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: :symlink}} ->
        {:ok, target} = File.read_link(path)
        resolved = Path.expand(target, Path.dirname(path))
        if within?(root, resolved), do: follow(root, resolved, hops - 1), else: :error

      _ ->
        if within?(root, path), do: {:ok, path}, else: :error
    end
  end

  defp within?(root, path), do: path == root or String.starts_with?(path, root <> "/")

  defp confine(tenants_root, request) when is_tuple(request) and tuple_size(request) >= 2 do
    with :ok <- workspace_root(tenants_root, elem(request, 1), request) do
      checked(request)
    end
  end

  defp confine(_tenants_root, request), do: {:error, {:unknown_request, request}}

  defp workspace_root(tenants_root, root, request) when is_binary(root) do
    expanded = Path.expand(root)

    with true <- expanded == root and String.starts_with?(root, tenants_root <> "/"),
         [_tenant, "workspaces", _environment] <- Path.split(Path.relative_to(root, tenants_root)) do
      present(tenants_root, root, request)
    else
      _ -> {:error, {:path_escapes_workspace, [root]}}
    end
  end

  defp workspace_root(_tenants_root, root, _request),
    do: {:error, {:path_escapes_workspace, [inspect(root)]}}

  # A root that does not exist yet may be created, looked at or cleared, so a
  # move can make the workspace on its new home; its existing parents must be
  # plain directories.
  defp present(tenants_root, root, request) do
    case File.lstat(root) do
      {:ok, %File.Stat{type: :directory}} ->
        :ok

      {:error, :enoent} ->
        if absent_root?(request) and plain_parents?(tenants_root, root),
          do: :ok,
          else: {:error, {:no_workspace, root}}

      _ ->
        {:error, {:path_escapes_workspace, [root]}}
    end
  end

  defp absent_root?({verb, _root, ""}) when verb in [:mkdir_p, :lstat, :rm_rf], do: true
  defp absent_root?(_request), do: false

  defp plain_parents?(tenants_root, root) do
    [tenant, "workspaces", _environment] = Path.split(Path.relative_to(root, tenants_root))

    Enum.all?(
      [Path.join(tenants_root, tenant), Path.join([tenants_root, tenant, "workspaces"])],
      fn dir ->
        match?({:ok, %File.Stat{type: :directory}}, File.lstat(dir)) or
          match?({:error, :enoent}, File.lstat(dir))
      end
    )
  end

  defp checked({:read_many, root, rels} = request), do: all(root, rels, request)
  defp checked({:manifest, _root} = request), do: {:ok, request}
  defp checked({:watch, _root, mode} = request) when mode in [:on, :off], do: {:ok, request}

  defp checked({:write_many, root, entries} = request),
    do: all(root, Enum.map(entries, &elem(&1, 0)), request)

  defp checked({:rename, root, from, to} = request), do: all(root, [from, to], request)
  defp checked({:git, root, rel, _args, _env} = request), do: all(root, [rel], request)

  defp checked({:run, root, [_ | _], opts} = request) when is_list(opts),
    do: all(root, [Keyword.get(opts, :cd, "")], request)

  defp checked({verb, root, rel} = request)
       when verb in [:read, :mkdir_p, :rm, :rm_rf, :lstat, :ls],
       do: all(root, [rel], request)

  defp checked({verb, root, rel, _bytes, _mode} = request) when verb == :write,
    do: all(root, [rel], request)

  defp checked({:set_aside, _root, date} = request) when is_binary(date) do
    case Date.from_iso8601(date) do
      {:ok, _date} -> {:ok, request}
      {:error, _} -> {:error, {:unknown_request, request}}
    end
  end

  defp checked({:tree, root, rel, _opts} = request), do: all(root, [rel], request)
  defp checked({:append, root, rel, _bytes} = request), do: all(root, [rel], request)
  defp checked(request), do: {:error, {:unknown_request, request}}

  defp all(root, rels, request) do
    case Enum.reject(rels, &match?({:ok, _}, inside(root, &1))) do
      [] -> {:ok, request}
      escaping -> {:error, {:path_escapes_workspace, Enum.map(escaping, &to_string/1)}}
    end
  end

  @impl GenServer
  def init(opts) do
    path = Keyword.fetch!(opts, :socket)
    _ = File.rm(path)
    File.mkdir_p!(Path.dirname(path))

    case :gen_tcp.listen(0, [:binary, packet: 4, ifaddr: {:local, path}, active: false]) do
      {:ok, listen} ->
        File.chmod!(path, 0o600)
        tenants_root = Keyword.fetch!(opts, :tenants_root)
        spawn_link(fn -> accept(listen, tenants_root) end)
        {:ok, %{listen: listen, path: path}}

      {:error, reason} ->
        {:stop, {:listen, path, reason}}
    end
  end

  @impl GenServer
  def terminate(_reason, state) do
    :gen_tcp.close(state.listen)
    File.rm(state.path)
  end

  defp accept(listen, tenants_root) do
    case :gen_tcp.accept(listen) do
      {:ok, socket} ->
        pid = spawn(fn -> receive(do: (:go -> serve(socket, tenants_root))) end)
        :ok = :gen_tcp.controlling_process(socket, pid)
        send(pid, :go)
        accept(listen, tenants_root)

      {:error, :closed} ->
        :ok
    end
  end

  @doc false
  def serve(socket, tenants_root) do
    case :gen_tcp.recv(socket, 0) do
      {:ok, frame} ->
        {ref, request} = :erlang.binary_to_term(frame, [:safe])
        answer(socket, tenants_root, ref, request)
        serve(socket, tenants_root)

      {:error, _closed} ->
        :ok
    end
  end

  defp answer(socket, tenants_root, ref, {:run, root, argv, opts} = request) do
    if Keyword.get(opts, :stdin, false),
      do: running(socket, tenants_root, ref, request, root, argv, opts),
      else: output(socket, tenants_root, ref, request, opts)
  end

  defp answer(socket, tenants_root, ref, {:watch, root, :on} = request) do
    case confine(Path.expand(tenants_root), request) do
      {:ok, _request} ->
        before = Local.snapshot(root)
        send_frame(socket, {ref, :ok})
        watching(socket, ref, root, before)

      refused ->
        send_frame(socket, {ref, refused})
    end
  end

  defp answer(socket, tenants_root, ref, request),
    do: send_frame(socket, {ref, handle(tenants_root, request)})

  defp output(socket, tenants_root, ref, request, opts) do
    on_output =
      if Keyword.get(opts, :stream, false),
        do: fn chunk -> send_frame(socket, {ref, {:output, chunk}}) end

    send_frame(socket, {ref, handle(tenants_root, request, on_output)})
  end

  # A run with a live input (`sandbox/FR-1560`): `{ref, {:stdin, bytes}}`,
  # `{ref, :stdin_close}` and `{ref, :cancel}` frames reach the child while its
  # output goes back as `{ref, {:output, chunk}}`; a dropped link kills it.
  defp running(socket, tenants_root, ref, request, root, argv, opts) do
    with {:ok, _request} <- confine(Path.expand(tenants_root), request),
         {:ok, runner} <- Local.start(nil, {:run, root, argv, opts}, self()) do
      relaying_run(socket, ref, runner)
    else
      {:error, _reason} = refused -> send_frame(socket, {ref, refused})
    end
  end

  defp relaying_run(socket, ref, runner) do
    :ok = :inet.setopts(socket, active: :once)

    receive do
      {:tcp, ^socket, frame} ->
        case :erlang.binary_to_term(frame, [:safe]) do
          {^ref, {:stdin, bytes}} -> send(runner, {:write, bytes})
          {^ref, :stdin_close} -> send(runner, :close)
          {^ref, :cancel} -> send(runner, :terminate)
          _other -> :ok
        end

        relaying_run(socket, ref, runner)

      {:tcp_closed, ^socket} ->
        Process.exit(self(), :kill)

      {^runner, {:data, chunk}} ->
        send_frame(socket, {ref, {:output, chunk}})
        relaying_run(socket, ref, runner)

      {^runner, {:exit_status, status}} ->
        :ok = :inet.setopts(socket, active: false)
        send_frame(socket, {ref, {:ok, %{status: status, output: ""}}})
    end
  end

  # One watched workspace per connection (`sandbox/FR-1563`, design D6): the
  # changes of each interval go out as one frame, until `watch(off)` or the
  # link closes.
  defp watching(socket, ref, root, before) do
    case :gen_tcp.recv(socket, 0, Local.watch_interval_ms()) do
      {:error, :timeout} ->
        now = Local.snapshot(root)

        case Local.changes(before, now) do
          [] -> :ok
          rels -> send_frame(socket, {ref, {:changed, rels}})
        end

        watching(socket, ref, root, now)

      _off_or_closed ->
        :ok
    end
  end

  defp send_frame(socket, term), do: :gen_tcp.send(socket, :erlang.term_to_binary(term))
end
