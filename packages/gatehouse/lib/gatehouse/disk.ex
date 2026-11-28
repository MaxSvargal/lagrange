defmodule Gatehouse.Disk do
  @moduledoc """
  The room a gate run needs (`testing/FR-1057`): the free bytes of the volumes
  under the checkout's `_build` and the temp directory, the floor of a run's
  kind, and the `environment:` refusal below it. The floor is
  `GATEHOUSE_DISK_FLOOR` (MB, `0` turns the check off), else
  `budget: [disk_floor_mb: N | %{kind => N}]` in `.gatehouse.exs`, else the
  kind's default. The `:free` option or the `:disk_free_bytes` override
  (`Gatehouse.Config.put_override/2`) stands for the reading, for a test.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @mib 1024 * 1024
  @gib 1024 * @mib
  @floors %{precommit: 1 * @gib, handback: 2 * @gib, prepush: 8 * @gib}
  @env "GATEHOUSE_DISK_FLOOR"

  @doc "The lower free byte count of the volumes holding `paths`, or `nil` when `df` cannot be read."
  @spec free([Path.t()]) :: non_neg_integer() | nil
  def free(paths), do: with({bytes, _path} <- lowest(paths), do: bytes)

  defp lowest(paths) do
    paths
    |> Enum.flat_map(fn path ->
      case df(existing(path)) do
        nil -> []
        bytes -> [{bytes, path}]
      end
    end)
    |> Enum.min_by(&elem(&1, 0), fn -> nil end)
  end

  defp existing(path) do
    cond do
      File.exists?(path) -> path
      Path.dirname(path) == path -> path
      true -> existing(Path.dirname(path))
    end
  end

  defp df(path) do
    with exe when is_binary(exe) <- System.find_executable("df"),
         {out, 0} <- System.cmd(exe, ["-Pk", path], stderr_to_stdout: true),
         [_header, row | _] <- String.split(out, "\n", trim: true),
         [_fs, _blocks, _used, available | _] <- String.split(row),
         {kib, ""} <- Integer.parse(available) do
      kib * 1024
    else
      _ -> nil
    end
  end

  @doc "The paths whose volumes a run under `root` fills."
  @spec paths(Path.t()) :: [Path.t()]
  def paths(root), do: [Path.join(root, "_build"), System.tmp_dir!()]

  @doc "The floor in bytes for a run of `kind` under `root`; `0` for a kind with none."
  @spec floor(atom(), Path.t()) :: non_neg_integer()
  def floor(kind, root) do
    case Integer.parse(env_floor()) do
      {mb, ""} when mb >= 0 -> mb * @mib
      _ -> configured(kind, root) || Map.get(@floors, kind, 0)
    end
  end

  defp env_floor do
    case Config.override(:disk_floor_env) do
      nil -> Gatehouse.Config.env(@env) || ""
      :unset -> ""
      value -> to_string(value)
    end
  end

  defp budget(root) do
    Config.section(:budget, root)
  rescue
    ArgumentError -> []
  end

  defp configured(kind, root) do
    case budget(root) |> Keyword.get(:disk_floor_mb) do
      mb when is_integer(mb) and mb >= 0 -> mb * @mib
      %{} = by_kind when is_map_key(by_kind, kind) -> by_kind[kind] * @mib
      _ -> nil
    end
  end

  @doc """
  `:ok`, or `{:environment, :disk, line}` when the room under `opts[:root]`
  is below the floor of `kind`; `:unreadable` when the reading failed.
  """
  @spec status(atom(), keyword()) :: :ok | :unreadable | {:environment, :disk, String.t()}
  def status(kind, opts \\ []) do
    root = Keyword.get_lazy(opts, :root, &Config.root/0)
    floor = floor(kind, root)

    cond do
      floor == 0 ->
        :ok

      reading = reading(root, opts) ->
        {free, volume} = reading
        if free < floor, do: {:environment, :disk, line(kind, free, floor, volume)}, else: :ok

      true ->
        :unreadable
    end
  end

  @doc "`status/2`, saying once that an unreadable reading went unchecked."
  @spec check(atom(), keyword()) :: :ok | {:environment, :disk, String.t()}
  def check(kind, opts \\ []) do
    case status(kind, opts) do
      :unreadable ->
        Mix.shell().info("disk: not checked, the free space could not be read")

      other ->
        other
    end
  end

  @doc "The free bytes and the volume path read now, or `nil`."
  @spec reading(Path.t(), keyword()) :: {non_neg_integer(), Path.t()} | nil
  def reading(root, opts \\ []) do
    paths = paths(root)

    case seam(opts) do
      :real -> lowest(paths)
      bytes when is_integer(bytes) -> {bytes, hd(paths)}
      _unreadable -> nil
    end
  end

  defp seam(opts) do
    case Keyword.fetch(opts, :free) do
      {:ok, value} -> call(value)
      :error -> call(Config.override(:disk_free_bytes) || :real)
    end
  end

  defp call(fun) when is_function(fun, 0), do: fun.()
  defp call(value), do: value

  @doc "The `environment:` line for a run of `kind` with `free` bytes on `volume` against `floor`."
  @spec line(atom(), non_neg_integer(), non_neg_integer(), Path.t()) :: String.t()
  def line(kind, free, floor, volume) do
    "environment: disk, #{size(free)} free on the volume of #{volume}, below the " <>
      "#{size(floor)} floor of #{kind}; free space with `mix gatehouse.lanes.prune --dry-run`, " <>
      "or set GATEHOUSE_DISK_FLOOR (MB)"
  end

  @doc "`bytes` as `121 MiB` or `8 GiB`."
  @spec size(non_neg_integer()) :: String.t()
  def size(bytes) when bytes < @gib, do: "#{div(bytes, @mib)} MiB"

  def size(bytes) do
    gib = Float.round(bytes / @gib, 1)
    if gib == trunc(gib), do: "#{trunc(gib)} GiB", else: "#{gib} GiB"
  end
end
