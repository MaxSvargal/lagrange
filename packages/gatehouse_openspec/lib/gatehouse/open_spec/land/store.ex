defmodule Gatehouse.OpenSpec.Land.Store do
  @moduledoc """
  The land queue and land log of `coding-loop/FR-155` (design D1), under
  `lagrange/land/` of the repository's common git directory, which every
  worktree of the repository shares. The queue is `queue/`, one file per
  entry named `<sequence>-<branch with slashes as dashes>.json`, written
  whole through a rename and read in name order; the log is `log.jsonl`,
  one outcome per line, appended.
  """
  @moduledoc tier: :internal

  @digits 16

  @doc "The land directory of the repository holding checkout `root`."
  @spec dir(Path.t()) :: Path.t()
  def dir(root) do
    {out, 0} =
      System.cmd("git", ["-C", root, "rev-parse", "--path-format=absolute", "--git-common-dir"],
        stderr_to_stdout: true
      )

    Path.join([String.trim(out), "lagrange", "land"])
  end

  @doc "The queue's entries in `dir`, first in first."
  @spec entries(Path.t()) :: [map()]
  def entries(dir) do
    dir
    |> queue_dir()
    |> Path.join("*.json")
    |> Path.wildcard()
    |> Enum.sort()
    |> Enum.flat_map(fn file ->
      case decode(file) do
        %{} = entry -> [Map.put(entry, "file", Path.basename(file))]
        nil -> []
      end
    end)
  end

  @doc """
  Adds `entry` (with `"branch"`) to the queue in `dir`, or, when its branch
  is queued, updates that entry in its place, keeping a change it named.
  """
  @spec put(Path.t(), map()) :: map()
  def put(dir, %{"branch" => branch} = entry) do
    File.mkdir_p!(queue_dir(dir))

    {file, entry} =
      case Enum.find(entries(dir), &(&1["branch"] == branch)) do
        nil ->
          {name(next_sequence(dir), branch), entry}

        queued ->
          kept =
            if entry["change"],
              do: Map.take(queued, ["held"]),
              else: Map.take(queued, ["change", "held"])

          {queued["file"], entry |> Map.merge(kept) |> Map.put("queued", queued["queued"])}
      end

    write(dir, file, entry)
  end

  @doc "Rewrites `entry` in place, keeping its file and so its place in the queue."
  @spec replace(Path.t(), map()) :: map()
  def replace(dir, %{"file" => file} = entry), do: write(dir, file, entry)

  defp write(dir, file, entry) do
    entry = Map.delete(entry, "file")
    path = Path.join(queue_dir(dir), file)
    temporary = path <> ".#{System.pid()}.tmp"
    File.write!(temporary, JSON.encode!(entry))
    File.rename!(temporary, path)
    Map.put(entry, "file", file)
  end

  @doc "Removes `entry` from the queue in `dir`."
  @spec remove(Path.t(), map()) :: :ok
  def remove(dir, %{"file" => file}) do
    File.rm(Path.join(queue_dir(dir), file))
    :ok
  end

  @doc "Appends `outcome` to the land log in `dir`."
  @spec log(Path.t(), map()) :: :ok
  def log(dir, outcome) do
    File.mkdir_p!(dir)
    File.write!(log_path(dir), JSON.encode!(outcome) <> "\n", [:append])
  end

  @doc "The last `count` outcomes of the land log in `dir`, oldest first."
  @spec outcomes(Path.t(), pos_integer()) :: [map()]
  def outcomes(dir, count) do
    case File.read(log_path(dir)) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.flat_map(fn line ->
          case JSON.decode(line) do
            {:ok, %{} = outcome} -> [outcome]
            _ -> []
          end
        end)
        |> Enum.take(-count)

      {:error, _} ->
        []
    end
  end

  defp next_sequence(dir) do
    last =
      dir
      |> entries()
      |> Enum.map(fn %{"file" => file} -> file |> String.split("-", parts: 2) |> hd() end)
      |> Enum.map(&String.to_integer/1)
      |> Enum.max(fn -> 0 end)

    max(System.os_time(:microsecond), last + 1)
  end

  defp name(sequence, branch) do
    seq = sequence |> Integer.to_string() |> String.pad_leading(@digits, "0")
    "#{seq}-#{String.replace(branch, "/", "-")}.json"
  end

  defp decode(file) do
    with {:ok, text} <- File.read(file),
         {:ok, %{} = entry} <- JSON.decode(text) do
      entry
    else
      _ -> nil
    end
  end

  defp queue_dir(dir), do: Path.join(dir, "queue")
  defp log_path(dir), do: Path.join(dir, "log.jsonl")
end
