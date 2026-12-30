defmodule Gatehouse.RawFile do
  @moduledoc """
  File reads, file tests and globs that bypass the node's file server.

  `File.read/1`, `File.regular?/1`, `Path.wildcard/2` and the `PATH` search
  of `System.cmd/3` are each a call to `:file_server_2`, one process for the
  whole node. A walk over a whole tree makes thousands of them, and every
  other process's file call waits behind them: on a loaded node a test that
  reads one file waits a minute on another test's walk. These run in the
  caller instead.
  """
  @moduledoc tier: :internal

  # A `:file_info` record that sets no field.
  @no_change List.to_tuple([:file_info | List.duplicate(:undefined, 13)])

  @doc "The contents of `path`, as `File.read/1` answers."
  @spec read(Path.t()) :: {:ok, binary()} | {:error, File.posix()}
  def read(path), do: :file.read_file(path, [:raw])

  @doc "The contents of `path`, as `File.read!/1` answers."
  @spec read!(Path.t()) :: binary()
  def read!(path) do
    case read(path) do
      {:ok, body} -> body
      {:error, reason} -> raise File.Error, reason: reason, action: "read file", path: path
    end
  end

  @doc "Gives the file `path` the time now, as `File.touch/1` does to one that exists."
  @spec touch(Path.t()) :: :ok | {:error, File.posix()}
  def touch(path) do
    now = System.os_time(:second)
    info = put_elem(put_elem(@no_change, 4, now), 5, now)
    :file.write_file_info(path, info, [:raw, time: :posix])
  end

  @doc "Whether `path` is a regular file, following links, as `File.regular?/1` answers."
  @spec regular?(Path.t()) :: boolean()
  def regular?(path), do: type(path) == :regular

  @doc "Whether `path` is a directory, following links, as `File.dir?/1` answers."
  @spec dir?(Path.t()) :: boolean()
  def dir?(path), do: type(path) == :directory

  @doc "Whether `path` exists, following links, as `File.exists?/1` answers."
  @spec exists?(Path.t()) :: boolean()
  def exists?(path), do: type(path) != nil

  defp type(path) do
    case :prim_file.read_file_info(path) do
      {:ok, info} -> elem(info, 2)
      {:error, _reason} -> nil
    end
  end

  @doc "The paths `glob` matches, as `Path.wildcard/2` answers, with its `match_dot` option."
  @spec wildcard(Path.t(), keyword()) :: [Path.t()]
  def wildcard(glob, opts \\ []) do
    listing = if opts[:match_dot], do: __MODULE__.Dotted, else: __MODULE__.Listing
    {:ok, cwd} = :prim_file.get_cwd()

    glob
    |> IO.chardata_to_string()
    |> String.to_charlist()
    |> :filelib.wildcard(cwd, listing)
    |> Enum.map(&IO.chardata_to_string/1)
  end

  @doc """
  The full path of the executable `name`, found once per node: `System.cmd/3`
  with a bare name searches `PATH` through the file server on every call.
  """
  @spec executable(String.t()) :: String.t()
  def executable(name) do
    key = {__MODULE__, :executable, name}

    case :persistent_term.get(key, nil) do
      nil ->
        found = System.find_executable(name) || name
        :persistent_term.put(key, found)
        found

      found ->
        found
    end
  end

  defmodule Listing do
    @moduledoc false
    # ⚠️ What `:filelib.wildcard/3` asks of a file module, answered without the file server;
    # a hidden name is left out, as `Path.wildcard/2` leaves it.
    def list_dir(dir) do
      case :prim_file.list_dir(dir) do
        {:ok, names} -> {:ok, Enum.reject(names, &hidden?/1)}
        other -> other
      end
    end

    def read_file_info(path), do: :prim_file.read_file_info(path)
    def read_link_info(path), do: :prim_file.read_link_info(path)

    defp hidden?([?. | _]), do: true
    defp hidden?(<<?., _::binary>>), do: true
    defp hidden?(_name), do: false
  end

  defmodule Dotted do
    @moduledoc false
    def list_dir(dir), do: :prim_file.list_dir(dir)
    def read_file_info(path), do: :prim_file.read_file_info(path)
    def read_link_info(path), do: :prim_file.read_link_info(path)
  end
end
