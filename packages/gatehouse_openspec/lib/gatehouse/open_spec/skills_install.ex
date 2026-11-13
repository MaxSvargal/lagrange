defmodule Gatehouse.OpenSpec.SkillsInstall do
  @moduledoc """
  Installs the skills shipped under `priv/claude_plugin/skills/` into the
  folders Claude Code and Cursor read, and the loop's MCP entry into their
  MCP settings (`coding-loop/FR-128` to `coding-loop/FR-131`).

  Every target it writes, a file or an MCP entry, is recorded with the
  SHA-256 of what was written in `.gatehouse/skills.json` under the root.
  A target it did not write (foreign) or one changed since (edited) is
  reported and never overwritten.

  `run/2` takes the mode (`:install`, `:check` or `:uninstall`) and
  options: `:root` (the scope's root), `:agents` (`[:claude, :cursor]`),
  `:source` (the shipped skills folder), `:scope` (`:project` or `:user`)
  and `:loop?` (whether the loop's mix task loads). It returns
  `%{changed: [{action, target}], reports: [{kind, target}], notes: [text]}`.
  """
  @moduledoc tier: :public

  @record ".gatehouse/skills.json"
  @server "lagrange-loop"
  @entry %{"command" => "mix", "args" => ["lagrange.loop", "mcp"]}
  @agents %{
    claude: %{skills: ".claude/skills", mcp: ".mcp.json"},
    cursor: %{skills: ".cursor/skills", mcp: ".cursor/mcp.json"}
  }

  @doc "The agents the command knows."
  def agents, do: Map.keys(@agents)

  @doc "Runs one mode over the targets the options name."
  def run(mode, opts) when mode in [:install, :check, :uninstall] do
    root = Keyword.fetch!(opts, :root)
    agents = Keyword.fetch!(opts, :agents)

    case agents -- agents() do
      [] ->
        :ok

      unknown ->
        raise ArgumentError, "unknown agents: #{Enum.map_join(unknown, ", ", &to_string/1)}"
    end

    record = read_record(root)
    targets = targets(agents, opts)
    state = %{changed: [], reports: [], notes: notes(agents, opts), record: record}

    state =
      case mode do
        :uninstall -> uninstall(root, owned(record, agents), state)
        _ -> Enum.reduce(targets, state, &visit(mode, root, &1, &2))
      end

    if mode != :check, do: write_record(root, state.record)

    %{
      changed: Enum.reverse(state.changed),
      reports: Enum.reverse(state.reports),
      notes: state.notes
    }
  end

  # Targets: {key, wanted content}. A file's key is its path under the
  # root; an MCP entry's is `<file>#lagrange-loop`.
  defp targets(agents, opts) do
    source = Keyword.fetch!(opts, :source)

    skill_dirs =
      for agent <- agents, agent == :claude or :claude not in agents, do: @agents[agent].skills

    files =
      for dir <- skill_dirs,
          rel <- shipped(source, ""),
          do: {:file, Path.join(dir, rel), File.read!(Path.join(source, rel))}

    mcp =
      if opts[:scope] == :project and opts[:loop?],
        do: for(agent <- agents, do: {:mcp, @agents[agent].mcp <> "#" <> @server, @entry}),
        else: []

    files ++ mcp
  end

  # The regular files under `source`, relative to it; a symlink is not
  # followed, so a link inside the shipped tree cannot pull in files from
  # elsewhere.
  defp shipped(source, rel) do
    path = Path.join(source, rel)

    case File.lstat!(path).type do
      :directory ->
        path |> File.ls!() |> Enum.sort() |> Enum.flat_map(&shipped(source, Path.join(rel, &1)))

      :regular ->
        [rel]

      _other ->
        []
    end
  end

  defp notes(agents, opts) do
    cond do
      opts[:scope] == :user ->
        [
          "the loop's MCP server is per project: in a project run " <>
            "`claude mcp add #{@server} -- mix lagrange.loop mcp`" <>
            if(:cursor in agents, do: " or add it to .cursor/mcp.json", else: "")
        ]

      not opts[:loop?] ->
        [
          "the loop is not installed (Mix.Tasks.Lagrange.Loop does not load): no MCP entry written"
        ]

      true ->
        []
    end
  end

  defp visit(mode, root, {kind, key, wanted}, state) do
    current = current(root, kind, key)
    recorded = state.record[key]
    wanted_sha = sha(kind, wanted)

    cond do
      current == nil and mode == :check ->
        report(state, :missing, key)

      current == nil ->
        put(root, kind, key, wanted, state, :written)

      recorded == nil ->
        report(state, :foreign, key)

      sha(kind, current) != recorded ->
        report(state, :edited, key)

      recorded == wanted_sha ->
        state

      mode == :check ->
        report(state, :outdated, key)

      true ->
        put(root, kind, key, wanted, state, :updated)
    end
  end

  defp uninstall(root, keys, state) do
    Enum.reduce(keys, state, fn key, state ->
      kind = if String.contains?(key, "#"), do: :mcp, else: :file
      current = current(root, kind, key)

      cond do
        current == nil ->
          %{state | record: Map.delete(state.record, key)}

        sha(kind, current) == state.record[key] ->
          remove(root, kind, key)

          %{
            state
            | record: Map.delete(state.record, key),
              changed: [{:removed, key} | state.changed]
          }

        true ->
          report(state, :edited, key)
      end
    end)
  end

  defp owned(record, agents) do
    prefixes = Enum.flat_map(agents, &[@agents[&1].skills <> "/", @agents[&1].mcp <> "#"])
    record |> Map.keys() |> Enum.filter(&String.starts_with?(&1, prefixes)) |> Enum.sort()
  end

  defp report(state, kind, key), do: %{state | reports: [{kind, key} | state.reports]}

  defp put(root, kind, key, wanted, state, action) do
    write(root, kind, key, wanted)

    %{
      state
      | record: Map.put(state.record, key, sha(kind, wanted)),
        changed: [{action, key} | state.changed]
    }
  end

  defp current(root, :file, key) do
    case File.read(Path.join(root, key)) do
      {:ok, text} -> text
      {:error, _} -> nil
    end
  end

  defp current(root, :mcp, key) do
    [file, server] = String.split(key, "#")
    get_in(read_json(Path.join(root, file)), ["mcpServers", server])
  end

  defp write(root, :file, key, text) do
    path = Path.join(root, key)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp write(root, :mcp, key, entry) do
    [file, server] = String.split(key, "#")
    path = Path.join(root, file)
    doc = read_json(path)
    servers = Map.put(doc["mcpServers"] || %{}, server, entry)
    write_json(path, Map.put(doc, "mcpServers", servers))
  end

  defp remove(root, :file, key) do
    path = Path.join(root, key)
    File.rm!(path)
    prune(Path.dirname(path), Path.join([root | key |> Path.split() |> Enum.take(2)]))
  end

  defp remove(root, :mcp, key) do
    [file, server] = String.split(key, "#")
    path = Path.join(root, file)
    doc = read_json(path)
    write_json(path, Map.update(doc, "mcpServers", %{}, &Map.delete(&1, server)))
  end

  # Removes empty folders from `dir` up to the agent's skills folder.
  defp prune(dir, stop) do
    if dir != stop and String.starts_with?(dir, stop) and File.ls(dir) == {:ok, []} do
      File.rmdir!(dir)
      prune(Path.dirname(dir), stop)
    end
  end

  defp sha(:file, text), do: :crypto.hash(:sha256, text) |> Base.encode16(case: :lower)
  defp sha(:mcp, entry), do: sha(:file, JSON.encode!(entry))

  defp read_record(root) do
    case read_json(Path.join(root, @record)) do
      %{"files" => files} -> files
      _ -> %{}
    end
  end

  defp write_record(root, record) when record == %{}, do: File.rm(Path.join(root, @record))
  defp write_record(root, record), do: write_json(Path.join(root, @record), %{"files" => record})

  defp read_json(path) do
    case File.read(path) do
      {:ok, text} -> JSON.decode!(text)
      {:error, _} -> %{}
    end
  end

  defp write_json(path, doc) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, [:json.format(doc), "\n"])
  end
end
