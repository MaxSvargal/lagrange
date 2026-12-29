defmodule Lagrange.Loop.LaneQueue do
  @moduledoc """
  The changes a row of the host profile's `lane_queue` names for its lane, in a
  word `changes=ID,ID` anywhere after the name (`coding-loop/FR-403`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.HostProfile

  @doc """
  The change folders of `root` the row of lane `name` (or `lane/NAME`) names,
  `[]` without one. A number stands for the one folder that starts with it.
  """
  @spec changes(Path.t(), String.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def changes(root, name) do
    with {:ok, %{lane_queue: file}} when is_binary(file) <- HostProfile.load(root),
         {:ok, text} <- File.read(file) do
      ids = ids(text, String.replace_prefix(name, "lane/", ""))

      folders =
        Path.wildcard(Path.join(root, "openspec/changes/*/")) |> Enum.map(&Path.basename/1)

      found = Enum.map(ids, &folder(folders, &1))

      case for({id, nil} <- Enum.zip(ids, found), do: id) do
        [] -> {:ok, Enum.uniq(found)}
        lost -> {:error, "#{file}: #{name} names #{Enum.join(lost, ", ")}, no one change here"}
      end
    else
      {:error, reason} when is_binary(reason) -> {:error, reason}
      _ -> {:ok, []}
    end
  end

  defp ids(text, name) do
    for line <- String.split(text, "\n"),
        [^name | words] <- [String.split(line)],
        "changes=" <> ids <- words,
        id <- String.split(ids, ",", trim: true),
        do: id
  end

  defp folder(folders, id) do
    case Enum.filter(
           folders,
           &(&1 == id or (id =~ ~r/\A\d+\z/ and String.starts_with?(&1, id <> "-")))
         ) do
      [folder] -> folder
      _ -> nil
    end
  end
end
