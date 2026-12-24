defmodule Gatehouse.Gates.DepsCompile do
  @moduledoc """
  The row a gate's step table opens with: the apps compiled between the start
  of the gate's VM and its first step (`testing/FR-2053`), warned when a
  dependency recompiled on a build cloned with the same `mix.lock`
  (`testing/FR-2054`).
  """

  alias Gatehouse.{Config, Result, Step}

  @name "deps compile"
  @named 5

  @doc "The row for the build under `root`, read before the first step runs."
  @spec row(Path.t()) :: Result.t()
  def row(root) do
    start = Config.override(:vm_started_at) || vm_started_at()
    apps = compiled(root, start)
    {status, message} = verdict(apps, root)

    %Result{
      step: %Step{name: @name, run: fn _ -> :ok end, fix: nil},
      status: status,
      seconds: max(System.os_time(:second) - start, 0) / 1,
      message: message,
      stats: %{"apps" => length(apps), "names" => Enum.take(apps, @named)}
    }
  end

  defp vm_started_at do
    up = System.monotonic_time() - :erlang.system_info(:start_time)
    System.os_time(:second) - System.convert_time_unit(up, :native, :second)
  end

  defp compiled(root, start) do
    [root, "_build", to_string(Mix.env()), "lib/*/.mix/compile.{elixir,erlang}"]
    |> Path.join()
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&written_since?(&1, start))
    |> Enum.map(&(&1 |> Path.dirname() |> Path.dirname() |> Path.basename()))
    |> Enum.uniq()
  end

  defp written_since?(path, start),
    do: match?({:ok, %{mtime: mtime}} when mtime >= start, File.stat(path, time: :posix))

  defp verdict(apps, root) do
    deps = Enum.filter(apps, &File.dir?(Path.join([root, "deps", &1])))

    case deps != [] && cloned_from(root) do
      source when is_binary(source) ->
        {:warned,
         "#{length(deps)} dependency apps recompiled on a build cloned from #{source} " <>
           "with the same mix.lock (ceiling 0): #{names(deps)}"}

      _ ->
        {:ok, "#{length(apps)} apps" <> if(apps == [], do: "", else: ": #{names(apps)}")}
    end
  end

  # The stamp's lines: the source, the time, the SHA-256 of the source's `mix.lock` (`testing/FR-2057`).
  defp cloned_from(root) do
    with {:ok, stamp} <- File.read(Path.join(root, "_build/.gatehouse-clone")),
         {:ok, lock} <- File.read(Path.join(root, "mix.lock")),
         [source, _time, hash] <- String.split(stamp, "\n", trim: true),
         true <- hash == Base.encode16(:crypto.hash(:sha256, lock), case: :lower) do
      source
    else
      _ -> nil
    end
  end

  defp names(apps) do
    more = length(apps) - @named
    Enum.join(Enum.take(apps, @named), ", ") <> if(more > 0, do: " and #{more} more", else: "")
  end
end
