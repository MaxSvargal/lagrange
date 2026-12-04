defmodule Gatehouse.HeavyRun.DockerDisk do
  @moduledoc """
  The Docker VM's free disk, read by `df` in a throwaway container, and the
  floor a heavy run refuses below (`testing/FR-945`). The floor is
  `heavy_run: [docker_free_floor:]` in `.gatehouse.exs`, 3 GB by default;
  `0` turns the check off. Below the floor the run first prunes stopped
  containers, the build cache and dangling images, and reads again
  (`testing/FR-1377`); `heavy_run: [docker_reclaim: false]` skips that.
  For a test, the `:docker_free_bytes` override
  (`Gatehouse.Config.put_override/2`) stands for the probe's answer, a list
  of them for successive readings, and `:docker_reclaim`, a function of a
  prune's `docker` arguments answering its output, for the prunes.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @default_floor 3_000_000_000
  @image "alpine:3.20.10@sha256:d9e853e87e55526f6b2917df91a2115c36dd7c696a35be12163d44e6e2a4b6bc"
  @timeout_ms 30_000
  @prunes [
    {"containers", ~w(container prune -f)},
    {"build cache", ~w(builder prune -f)},
    {"images", ~w(image prune -f)}
  ]

  @doc "Raises below the floor once reclaiming has not lifted the disk; prints a skip when it cannot tell."
  @spec check!(Path.t()) :: :ok
  def check!(root \\ Config.root()) do
    settings = settings(root)
    floor = Keyword.get(settings, :docker_free_floor, @default_floor)

    if floor > 0,
      do: settle(probe(), floor, Keyword.get(settings, :docker_reclaim, true)),
      else: :ok
  end

  defp settle({:ok, free}, floor, true) when free < floor do
    reclaim(free, floor)
    settle(probe(), floor, :reclaimed)
  end

  defp settle(reading, floor, reclaim), do: refuse_below(reading, floor, reclaim)

  defp probe do
    case Config.override(:docker_free_bytes) do
      [reading | rest] ->
        if rest != [], do: Config.put_override(:docker_free_bytes, rest)
        reading

      nil ->
        free_bytes()

      reading ->
        reading
    end
  end

  defp reclaim(free, floor) do
    freed =
      Enum.map_join(@prunes, ", ", fn {what, args} -> "#{what} #{reclaimed(prune(args))}" end)

    IO.puts(
      :stderr,
      "heavy run: the Docker VM has #{size(free)} free, below the #{size(floor)} floor; " <>
        "reclaimed #{freed}"
    )
  end

  defp prune(args) do
    case Config.override(:docker_reclaim) do
      fun when is_function(fun, 1) ->
        fun.(args)

      nil ->
        case System.find_executable("docker") do
          nil -> "no docker executable"
          docker -> docker |> System.cmd(args, stderr_to_stdout: true) |> elem(0)
        end
    end
  end

  defp reclaimed(output) do
    case Regex.run(~r/Total reclaimed space:\s*(\S+)/, output) do
      [_, space] -> space
      nil -> "nothing (#{output |> String.trim() |> String.split("\n") |> hd()})"
    end
  end

  @doc """
  The `heavy_run:` keyword of `.gatehouse.exs` at `root`: the floor, the reclaim, and the
  queue's `hang_minutes` (`testing/FR-1356`). Unvalidated: a turn taken from
  one package's suite may not have loaded the extensions `.gatehouse.exs`
  names, and these keys need none of them.
  """
  @spec settings(Path.t()) :: keyword()
  def settings(root) do
    file = Config.path(root)
    {config, _} = if File.regular?(file), do: Code.eval_file(file), else: {[], []}
    Keyword.get(config, :heavy_run, [])
  end

  defp refuse_below({:ok, free}, floor, reclaim) when free < floor do
    after_reclaim =
      if reclaim == :reclaimed,
        do: " after reclaiming stopped containers, the build cache and dangling images",
        else: ", with the reclaim off"

    Mix.raise(
      "heavy run: the Docker VM has #{size(free)} free, below the #{size(floor)} floor" <>
        after_reclaim <>
        ". See what else to clean with `docker system df`; in .gatehouse.exs, " <>
        "`heavy_run: [docker_free_floor: 0]` turns the check off and " <>
        "`heavy_run: [docker_reclaim: false]` the reclaim"
    )
  end

  defp refuse_below({:ok, _free}, _floor, _reclaim), do: :ok

  defp refuse_below({:error, reason}, _floor, _reclaim) do
    IO.puts(:stderr, "heavy run: Docker disk check skipped: #{reason}")
  end

  @doc "Free bytes on `/` in a container, which is the Docker VM's data disk."
  @spec free_bytes() :: {:ok, non_neg_integer()} | {:error, String.t()}
  def free_bytes do
    task = Task.async(fn -> df() end)

    case Task.yield(task, @timeout_ms) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      nil -> {:error, "docker did not answer in #{div(@timeout_ms, 1000)}s"}
    end
  end

  defp df do
    with docker when is_binary(docker) <- System.find_executable("docker"),
         {out, 0} <-
           System.cmd(docker, ["run", "--rm", "--entrypoint", "df", @image, "-Pk", "/"],
             stderr_to_stdout: true
           ) do
      parse(out)
    else
      nil -> {:error, "no docker executable"}
      {out, _status} -> {:error, out |> String.trim() |> String.split("\n") |> hd()}
    end
  end

  @doc false
  @spec parse(String.t()) :: {:ok, non_neg_integer()} | {:error, String.t()}
  def parse(output) do
    with [_header, row | _] <- String.split(output, "\n", trim: true),
         [_fs, _blocks, _used, available | _] <- String.split(row),
         {kib, ""} <- Integer.parse(available) do
      {:ok, kib * 1024}
    else
      _ -> {:error, "unreadable df output: #{inspect(output)}"}
    end
  end

  defp size(bytes) when bytes < 1_000_000_000, do: "#{div(bytes, 1_000_000)} MB"

  defp size(bytes) do
    gb = Float.round(bytes / 1_000_000_000, 1)
    if gb == trunc(gb), do: "#{trunc(gb)} GB", else: "#{gb} GB"
  end
end
