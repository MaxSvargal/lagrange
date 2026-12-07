defmodule Lagrange.Storage.Backend do
  use Lagrange.Boundary,
    top_level?: true,
    dirty_xrefs: [Lagrange.Storage.Filesystem, Lagrange.Storage.Repository]

  @moduledoc """
  The one door through which the platform touches a workspace's files
  (`sandbox/FR-1558`, `sandbox/FR-1559`).

  Every function takes an absolute path. A path under
  `<storage root>/<tenant>/workspaces/<environment>` belongs to that
  workspace, whose home decides the backend: `Lagrange.Storage.Backend.Local`
  for a workspace with no home or a home on this host, and
  `Lagrange.Storage.Backend.Gateway` for one homed on a remote gateway. Any
  other path is local.

  The home lookup is configured, since storage does not know gateways:

      config :lagrange_storage, Lagrange.Storage.Backend, homes: MyHomes

  `MyHomes.home(workspace_key)` answers `nil` for a workspace on this host and
  `{:gateway, transport, ref}` for a remote home. `transport.socket(ref)` answers
  `{:ok, unix_socket_path}` of a link to that gateway's workspace service
  (`Lagrange.Storage.Backend.Gateway`).
  """
  @moduledoc tier: :public

  alias Lagrange.Storage.Backend.Local

  @typedoc "A request one backend answers, against a workspace root and a path relative to it."
  @type request ::
          {:read, String.t(), String.t()}
          | {:read_many, String.t(), [String.t()]}
          | {:write, String.t(), String.t(), iodata(), non_neg_integer() | nil}
          | {:write_many, String.t(), [write_entry()]}
          | {:append, String.t(), String.t(), iodata()}
          | {:mkdir_p, String.t(), String.t()}
          | {:rm, String.t(), String.t()}
          | {:rm_rf, String.t(), String.t()}
          | {:rename, String.t(), String.t(), String.t()}
          | {:lstat, String.t(), String.t()}
          | {:ls, String.t(), String.t()}
          | {:tree, String.t(), String.t(), keyword()}
          | {:git, String.t(), String.t(), [String.t()], [{String.t(), String.t() | nil}]}
          | {:run, String.t(), [String.t()], keyword()}
          | {:manifest, String.t()}
          | {:watch, String.t(), :on | :off}
          | {:set_aside, String.t(), String.t()}
          | {:moved_copies, non_neg_integer(), String.t(), boolean()}

  @typedoc """
  One entry of a `write_many`: a file's bytes, a directory or a symlink, with
  its mode and, optionally, its POSIX mtime.
  """
  @type write_entry ::
          {String.t(), iodata() | :directory | {:symlink, String.t()}, non_neg_integer() | nil}
          | {String.t(), iodata() | :directory | {:symlink, String.t()}, non_neg_integer() | nil,
             integer() | nil}

  @typedoc "One entry of a tree listing."
  @type entry :: %{
          path: String.t(),
          type: :regular | :directory | :symlink | :other,
          size: non_neg_integer(),
          mtime: integer(),
          mode: non_neg_integer()
        }

  @doc "Answers `request` at `at`, the backend's own handle for where the workspace lives."
  @callback call(at :: term(), request()) :: term()

  @doc "Answers a `:run` request, calling `on_output` with each chunk of output as it arrives."
  @callback stream(at :: term(), request(), on_output :: (binary() -> any())) :: term()

  @doc """
  Starts a `:run` whose input stays open, answering a runner that sends `owner`
  `{runner, {:data, chunk}}` and `{runner, {:exit_status, status}}`, and takes
  `{:write, iodata}`, `:close` (the child's EOF) and `:terminate`.
  """
  @callback start(at :: term(), request(), owner :: pid()) :: {:ok, pid()} | {:error, term()}

  @doc "Sends `subscriber` the workspace's file changes until `unwatch/1`."
  @callback watch(at :: term(), root :: String.t(), subscriber :: pid()) ::
              {:ok, pid()} | {:error, term()}

  @doc """
  The backend and handle for `path`, and the workspace root and relative path
  the request names.
  """
  @spec resolve(String.t()) :: {module(), term(), String.t(), String.t()}
  def resolve(path) when is_binary(path) do
    expanded = Path.expand(path)

    case workspace_of(expanded) do
      {key, root, relative} ->
        case home(key) do
          nil ->
            {Local, nil, root, relative}

          {:gateway, transport, ref} ->
            {Lagrange.Storage.Backend.Gateway, {transport, ref}, root, relative}
        end

      nil ->
        {Local, nil, expanded, ""}
    end
  end

  @doc "The workspace key of `path` (`<tenant>/workspaces/<environment>`), or `nil` outside a workspace."
  @spec workspace_key(String.t()) :: String.t() | nil
  def workspace_key(path) do
    case workspace_of(Path.expand(path)) do
      {key, _root, _relative} -> key
      nil -> nil
    end
  end

  @doc "Whether `path` lives on a remote home."
  @spec remote?(String.t()) :: boolean()
  def remote?(path), do: elem(resolve(path), 0) != Local

  @spec read(String.t()) :: {:ok, binary()} | {:error, term()}
  def read(path), do: dispatch(path, fn root, rel -> {:read, root, rel} end)

  @doc "Reads several files of one workspace in one request; each answer is `{:ok, bytes}` or `{:error, reason}`."
  @spec read_many(String.t(), [String.t()]) :: %{String.t() => {:ok, binary()} | {:error, term()}}
  def read_many(path, relatives),
    do:
      dispatch(path, fn root, rel -> {:read_many, root, Enum.map(relatives, &join(rel, &1))} end)

  @spec write(String.t(), iodata(), keyword()) :: :ok | {:error, term()}
  def write(path, bytes, opts \\ []),
    do: dispatch(path, fn root, rel -> {:write, root, rel, bytes, opts[:mode]} end)

  @doc "Writes several files of one workspace in one request, creating parent directories."
  @spec write_many(String.t(), [write_entry()]) :: :ok | {:error, term()}
  def write_many(path, entries) do
    dispatch(path, fn root, rel ->
      {:write_many, root,
       Enum.map(entries, fn entry -> put_elem(entry, 0, join(rel, elem(entry, 0))) end)}
    end)
  end

  @doc "Appends `bytes` to the file at `path`, creating it."
  @spec append(String.t(), iodata()) :: :ok | {:error, term()}
  def append(path, bytes), do: dispatch(path, fn root, rel -> {:append, root, rel, bytes} end)

  @doc """
  A collectable that writes what is collected into the file at `path`,
  truncating it first, one append per chunk, so a large body never sits in
  memory; a refused write raises `File.Error`.
  """
  @spec into(String.t()) :: Collectable.t()
  def into(path), do: %Lagrange.Storage.Backend.Into{path: path}

  @spec mkdir_p(String.t()) :: :ok | {:error, term()}
  def mkdir_p(path), do: dispatch(path, fn root, rel -> {:mkdir_p, root, rel} end)

  @spec rm(String.t()) :: :ok | {:error, term()}
  def rm(path), do: dispatch(path, fn root, rel -> {:rm, root, rel} end)

  @spec rm_rf(String.t()) :: {:ok, [String.t()]} | {:error, term(), String.t()}
  def rm_rf(path), do: dispatch(path, fn root, rel -> {:rm_rf, root, rel} end)

  @spec rename(String.t(), String.t()) :: :ok | {:error, term()}
  def rename(from, to) do
    case {resolve(from), resolve(to)} do
      {{Local, nil, from_path, ""}, {Local, nil, to_path, ""}} ->
        File.rename(from_path, to_path)

      {{mod, at, root, rel}, {_mod, _at, _root, to_rel}} ->
        mod.call(at, {:rename, root, rel, to_rel})
    end
  end

  @spec lstat(String.t()) :: {:ok, File.Stat.t()} | {:error, term()}
  def lstat(path), do: dispatch(path, fn root, rel -> {:lstat, root, rel} end)

  @spec ls(String.t()) :: {:ok, [String.t()]} | {:error, term()}
  def ls(path), do: dispatch(path, fn root, rel -> {:ls, root, rel} end)

  @spec exists?(String.t()) :: boolean()
  def exists?(path), do: match?({:ok, _}, lstat(path))

  @spec dir?(String.t()) :: boolean()
  def dir?(path), do: match?({:ok, %File.Stat{type: :directory}}, lstat(path))

  @spec regular?(String.t()) :: boolean()
  def regular?(path), do: match?({:ok, %File.Stat{type: :regular}}, lstat(path))

  @doc """
  Every entry under `path` with its size, mtime and mode, in one request
  (`sandbox/FR-1559/S2`). `:skip` names directory basenames not descended
  into; `targets: true` adds each symlink's `:target`.
  """
  @spec tree(String.t(), keyword()) :: {:ok, [entry()]} | {:error, term()}
  def tree(path, opts \\ []), do: dispatch(path, fn root, rel -> {:tree, root, rel, opts} end)

  @doc "Runs git in `root` with `env` merged over the child environment: `{output, status}`."
  @spec git(String.t(), [String.t()], [{String.t(), String.t() | nil}]) ::
          {binary(), non_neg_integer()}
  def git(root, args, env), do: dispatch(root, fn root, rel -> {:git, root, rel, args, env} end)

  @doc """
  Runs `argv` with the workspace as its working directory, where the
  workspace lives (`sandbox/FR-1560`).

  Options: `:env` (`[{name, value}]`), `:cd` (a path inside the workspace),
  `:on_output` (called with each chunk; the answer's output is then empty).
  Answers `{:ok, %{status: status, output: output}}` or `{:error, reason}`.
  """
  @spec run(String.t(), [String.t()], keyword()) ::
          {:ok, %{status: integer(), output: binary()}} | {:error, term()}
  def run(path, argv, opts \\ []) do
    {mod, at, root, rel} = resolve(path)
    {on_output, opts} = Keyword.pop(opts, :on_output)
    request = {:run, root, argv, Keyword.put_new(opts, :cd, rel)}

    case on_output do
      nil -> mod.call(at, request)
      fun -> mod.stream(at, request, fun)
    end
  end

  @doc """
  Starts `argv` as `run/3` does, with its input held open (`sandbox/FR-1560`):
  the answer is a handle that sends the calling process `{handle, {:data, chunk}}`
  for each chunk of output and `{handle, {:exit_status, status}}` once, and takes
  `{:write, iodata}`, `:close` (the child's EOF) and `:terminate`. `:clean_env`
  starts the child from an empty environment plus `:env`.
  """
  @spec start(String.t(), [String.t()], keyword()) :: {:ok, pid()} | {:error, term()}
  def start(path, argv, opts \\ []) do
    {mod, at, root, rel} = resolve(path)
    mod.start(at, {:run, root, argv, Keyword.put_new(opts, :cd, rel)}, self())
  end

  @doc "Sorted lines of path, size, mode and sha256 for every file of a workspace (`sandbox/FR-1561`)."
  @spec manifest(String.t()) :: {:ok, [String.t()]} | {:error, term()}
  def manifest(root), do: dispatch(root, fn root, _rel -> {:manifest, root} end)

  @doc """
  Sends `subscriber` a `{:file_event, watcher, {path, events}}` for each file
  of the workspace at `root` that changes, at most every 250 ms, where the
  workspace lives (`sandbox/FR-1563`); `{:file_event, watcher, :stop}` when the
  link drops. The same messages as `FileSystem`. `unwatch/1` ends it.
  """
  @spec watch(String.t(), pid()) :: {:ok, pid()} | {:error, term()}
  def watch(root, subscriber \\ self()) do
    {mod, at, root, _rel} = resolve(root)
    mod.watch(at, root, subscriber)
  end

  @doc "Ends a `watch/2`."
  @spec unwatch(pid()) :: :ok
  def unwatch(watcher) do
    send(watcher, :unwatch)
    :ok
  end

  defp dispatch(path, request) do
    {mod, at, root, rel} = resolve(path)
    mod.call(at, request.(root, rel))
  end

  defp home(key) do
    case Lagrange.Config.get_env(:lagrange_storage, __MODULE__, [])[:homes] do
      nil -> nil
      homes -> homes.home(key)
    end
  end

  defp workspace_of(expanded) do
    with root when is_binary(root) and root != "" <- Lagrange.Storage.Filesystem.root(),
         root = Path.expand(root),
         true <- String.starts_with?(expanded, root <> "/"),
         [tenant, "workspaces", environment | rest] <-
           Path.split(Path.relative_to(expanded, root)) do
      key = Path.join([tenant, "workspaces", environment])
      {key, Path.join(root, key), join("", rest)}
    else
      _ -> nil
    end
  end

  defp join("", []), do: ""
  defp join("", rest) when is_list(rest), do: Path.join(rest)
  defp join("", file), do: file
  defp join(rel, file), do: Path.join(rel, file)
end
