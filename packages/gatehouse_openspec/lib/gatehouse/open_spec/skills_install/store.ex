defmodule Gatehouse.OpenSpec.SkillsInstall.Store do
  @moduledoc """
  Reads, writes and removes one install target under a root
  (`coding-loop/FR-128` to `FR-131`): a file by its path, or a JSON MCP
  entry by `<file>#<server>`. A JSON file left with no server and no other
  key is removed; empty folders are pruned up to the agent's skills folder.
  """
  @moduledoc tier: :internal

  @doc "The target's current content, nil when absent."
  def current(root, :file, key) do
    case File.read(Path.join(root, key)) do
      {:ok, text} -> text
      {:error, _} -> nil
    end
  end

  def current(root, :mcp, key) do
    [file, server] = String.split(key, "#")
    get_in(read_json(Path.join(root, file)), ["mcpServers", server])
  end

  @doc "Writes the target's content."
  def write(root, :file, key, text) do
    path = Path.join(root, key)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  def write(root, :mcp, key, entry) do
    [file, server] = String.split(key, "#")
    path = Path.join(root, file)
    doc = read_json(path)
    servers = Map.put(doc["mcpServers"] || %{}, server, entry)
    write_json(path, Map.put(doc, "mcpServers", servers))
  end

  @doc "Removes the target."
  def remove(root, :file, key) do
    path = Path.join(root, key)
    File.rm!(path)
    prune(Path.dirname(path), Path.join([root | key |> Path.split() |> Enum.take(2)]))
  end

  def remove(root, :mcp, key) do
    [file, server] = String.split(key, "#")
    path = Path.join(root, file)

    case Map.update(read_json(path), "mcpServers", %{}, &Map.delete(&1, server)) do
      %{"mcpServers" => servers} = doc when servers == %{} and map_size(doc) == 1 ->
        File.rm!(path)

      doc ->
        write_json(path, doc)
    end
  end

  @doc "The SHA-256 of a target's content, as recorded."
  def sha(:file, text), do: :crypto.hash(:sha256, text) |> Base.encode16(case: :lower)
  def sha(:mcp, entry), do: sha(:file, JSON.encode!(entry))

  @doc "The JSON document at `path`, an empty map when absent."
  def read_json(path) do
    case File.read(path) do
      {:ok, text} -> JSON.decode!(text)
      {:error, _} -> %{}
    end
  end

  @doc "Writes `doc` as formatted JSON."
  def write_json(path, doc) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, [:json.format(doc), "\n"])
  end

  defp prune(dir, stop) do
    if dir != stop and String.starts_with?(dir, stop) and File.ls(dir) == {:ok, []} do
      File.rmdir!(dir)
      prune(Path.dirname(dir), stop)
    end
  end
end
