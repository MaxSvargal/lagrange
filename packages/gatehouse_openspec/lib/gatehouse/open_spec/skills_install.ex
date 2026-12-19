defmodule Gatehouse.OpenSpec.SkillsInstall do
  @moduledoc """
  Installs the skills shipped under `priv/claude_plugin/skills/` into the
  folders each agent harness reads, and the loop's MCP entry into their
  MCP settings (`coding-loop/FR-128` to `FR-131`, `FR-380`, `FR-383`).
  Role `:loop` installs the skills `.gatehouse.exs` declares, recorded in
  `.gatehouse/skills.json`; `:operator` installs the others and the MCP
  entry as local-only files (`.gatehouse/skills.local.json`, listed in
  `.git/info/exclude`), and for Claude Code enables the gatehouse-openspec
  plugin at local scope; with a loop host the MCP entry runs the loop's
  server there over ssh (`coding-loop/FR-10307`). Each target is recorded with the SHA-256 of what
  was written; a foreign, edited or (operator) tracked target is reported
  and never overwritten, and a recorded target no longer wanted is stale.

  `run/2` takes the mode (`:install`, `:check`, `:uninstall`) and options
  `:root`, `:agents`, `:role`, `:declared`, `:source`, `:scope`, `:loop?`,
  `:host` (`loop_host/1`);
  it returns `%{changed: [{action, key}], reports: [{kind, key}], notes: [text]}`.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.SkillsInstall.{Checkout, Store}

  @records %{loop: ".gatehouse/skills.json", operator: ".gatehouse/skills.local.json"}
  @server "lagrange-loop"
  @command ["mix", "lagrange.loop", "mcp"]
  @plugin ".claude/settings.local.json#enabledPlugins/gatehouse-openspec@gatehouse"
  @agents %{
    claude: %{
      skills: ".claude/skills",
      mcp: {:json, ".mcp.json"},
      reads: [],
      plugin: @plugin
    },
    cursor: %{
      skills: ".cursor/skills",
      mcp: {:json, ".cursor/mcp.json"},
      reads: [".claude/skills", ".agents/skills"]
    },
    codex: %{skills: ".agents/skills", mcp: {:toml, ".codex/config.toml"}, reads: []},
    agents: %{skills: ".agents/skills", mcp: nil, reads: []}
  }

  @doc """
  The `{ssh target, checkout}` of the loop host the located estate names for
  this checkout's repository, nil when it names none or this is that host.
  """
  def loop_host({:ok, %{source: source, repo: name, estate: estate}})
      when source != :host_copy and is_binary(name) do
    with %{host: host} when is_binary(host) <- estate.repos[name],
         %{loop_owner: owner, address: address} <- estate.hosts[host] do
      {"#{owner}@#{address}", "~/loops/#{name}"}
    else
      _ -> nil
    end
  end

  def loop_host(_located), do: nil

  @doc "The agents the command knows."
  def agents, do: Map.keys(@agents)

  @doc "The skill names under `skills: [only:]` of the `.gatehouse.exs` at `root`, `nil` when absent."
  def declared(root) do
    case :skills |> Gatehouse.Config.section(root) |> Keyword.validate!(only: nil) do
      [only: nil] ->
        nil

      [only: names] when is_list(names) ->
        if Enum.all?(names, &is_binary/1), do: names, else: bad_only(names)

      [only: other] ->
        bad_only(other)
    end
  end

  defp bad_only(value),
    do:
      raise(
        ArgumentError,
        "skills: [only:] must be a list of skill names, got: #{inspect(value)}"
      )

  @doc "Runs one mode over the targets the options name."
  def run(mode, opts) when mode in [:install, :check, :uninstall] do
    root = Keyword.fetch!(opts, :root)
    agents = Keyword.fetch!(opts, :agents)
    role = Keyword.get(opts, :role, :loop)
    known!(agents)
    targets = targets(agents, skills(role, opts), role, opts)
    checkout = if role == :operator, do: Checkout.open(root)

    state = %{
      changed: [],
      reports: [],
      notes: notes(agents, role, opts),
      record: read_record(root, role),
      other: read_record(root, other(role)),
      tracked: Checkout.tracked(checkout, root, Enum.map(targets, &elem(&1, 1)))
    }

    state =
      state
      |> pass(mode, root, targets, owned(state.record, agents))
      |> exclude(mode, checkout)

    if mode != :check, do: write_record(root, role, state.record)

    %{
      changed: Enum.reverse(state.changed),
      reports: Enum.reverse(state.reports),
      notes: state.notes
    }
  end

  defp known!(agents) do
    case agents -- agents() do
      [] ->
        :ok

      unknown ->
        raise ArgumentError, "unknown agents: #{Enum.map_join(unknown, ", ", &to_string/1)}"
    end
  end

  defp pass(state, :uninstall, root, _targets, owned),
    do: Enum.reduce(owned, state, &drop(root, &1, &2))

  defp pass(state, mode, root, targets, owned) do
    state = Enum.reduce(targets, state, &visit(mode, root, &1, &2))
    wanted = MapSet.new(targets, &elem(&1, 1))
    stale = Enum.reject(owned, &MapSet.member?(wanted, &1))
    Enum.reduce(stale, state, &stale(mode, root, &1, &2))
  end

  defp exclude(state, _mode, nil), do: state

  defp exclude(state, :check, checkout),
    do:
      checkout
      |> Checkout.unexcluded(state.record, @records.operator)
      |> Enum.reduce(state, &report(&2, :unexcluded, &1))

  defp exclude(state, _mode, checkout) do
    Checkout.write(checkout, state.record, @records.operator)
    state
  end

  defp other(:loop), do: :operator
  defp other(:operator), do: :loop

  defp skills(role, opts) do
    source = Keyword.fetch!(opts, :source)

    shipped =
      source |> File.ls!() |> Enum.filter(&File.dir?(Path.join(source, &1))) |> Enum.sort()

    declared = Keyword.get(opts, :declared) || shipped

    case declared -- shipped do
      [] ->
        :ok

      unknown ->
        raise ArgumentError,
              "skills: [only:] names #{Enum.join(unknown, ", ")}, not shipped; " <>
                "shipped: #{Enum.join(shipped, ", ")}"
    end

    if role == :loop, do: declared, else: shipped -- declared
  end

  defp targets(agents, skills, role, opts) do
    source = Keyword.fetch!(opts, :source)

    files =
      for dir <- skill_dirs(agents),
          skill <- skills,
          rel <- shipped(source, skill),
          do: {:file, Path.join(dir, rel), File.read!(Path.join(source, rel))}

    local? = role == :operator and opts[:scope] == :project

    mcp =
      if local? and (opts[:loop?] || opts[:host]),
        do: Enum.flat_map(agents, &mcp_target(@agents[&1].mcp, command(opts[:host]))),
        else: []

    plugin =
      if local?,
        do:
          for(agent <- agents, key <- List.wrap(@agents[agent][:plugin]), do: {:json, key, true}),
        else: []

    files ++ mcp ++ plugin
  end

  defp skill_dirs(agents) do
    written =
      agents |> Enum.reject(&(&1 == :cursor)) |> Enum.map(&@agents[&1].skills) |> Enum.uniq()

    if :cursor in agents and not Enum.any?(written, &(&1 in @agents.cursor.reads)),
      do: written ++ [@agents.cursor.skills],
      else: written
  end

  defp command(nil), do: @command
  defp command({target, dir}), do: ["ssh", target, "cd #{dir} && #{Enum.join(@command, " ")}"]

  defp mcp_target({:json, file}, [command | args]),
    do: [{:json, file <> "#" <> @server, %{"command" => command, "args" => args}}]

  defp mcp_target({:toml, file}, [command | args]),
    do: [
      {:file, file,
       "[mcp_servers.#{@server}]\ncommand = #{JSON.encode!(command)}\nargs = [#{Enum.map_join(args, ", ", &JSON.encode!/1)}]\n"}
    ]

  defp mcp_target(nil, _command), do: []

  # ⚠️ A symlink is not followed, so a link inside the shipped tree cannot pull in files
  # from elsewhere.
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

  defp notes(_agents, :loop, _opts), do: []

  defp notes(agents, :operator, opts) do
    cond do
      opts[:scope] == :user ->
        [
          "the loop's MCP server is per project: in a project run " <>
            "`claude mcp add #{@server} -- mix lagrange.loop mcp`" <>
            if(:cursor in agents, do: " or add it to .cursor/mcp.json", else: "")
        ]

      !opts[:loop?] and !opts[:host] ->
        [
          "the loop is not installed (Mix.Tasks.Lagrange.Loop does not load): no MCP entry written"
        ]

      :codex in agents ->
        ["Codex reads .codex/config.toml only in a project it trusts"]

      true ->
        []
    end
  end

  defp visit(mode, root, {kind, key, wanted}, state) do
    current = Store.current(root, kind, key)
    wanted_sha = Store.sha(kind, wanted)
    {recorded, state} = recorded(mode, kind, key, current, state)

    cond do
      tracked?(state, key) ->
        report(state, :tracked, key)

      current == nil and mode == :check ->
        report(state, :missing, key)

      current == nil ->
        put(root, kind, key, wanted, state, :written)

      recorded == nil ->
        report(state, :foreign, key)

      Store.sha(kind, current) != recorded ->
        report(state, :edited, key)

      recorded == wanted_sha ->
        state

      mode == :check ->
        report(state, :outdated, key)

      true ->
        put(root, kind, key, wanted, state, :updated)
    end
  end

  defp recorded(mode, kind, key, current, state) do
    case {state.record[key], current && state.other[key]} do
      {nil, other} when other != nil ->
        cond do
          Store.sha(kind, current) != other -> {nil, state}
          mode == :check -> {other, state}
          true -> {other, adopt(state, key, other)}
        end

      {recorded, _} ->
        {recorded, state}
    end
  end

  defp adopt(state, key, sha),
    do: %{
      state
      | record: Map.put(state.record, key, sha),
        changed: [{:adopted, key} | state.changed]
    }

  defp stale(:check, _root, key, state), do: report(state, :stale, key)
  defp stale(:install, root, key, state), do: drop(root, key, state)

  # ⚠️ Keeps the file when the other role's record also holds it.
  defp drop(root, key, state) do
    kind = if String.contains?(key, "#"), do: :json, else: :file
    current = Store.current(root, kind, key)

    cond do
      current == nil or Map.has_key?(state.other, key) ->
        %{state | record: Map.delete(state.record, key)}

      Store.sha(kind, current) == state.record[key] ->
        Store.remove(root, kind, key)

        %{
          state
          | record: Map.delete(state.record, key),
            changed: [{:removed, key} | state.changed]
        }

      true ->
        report(state, :edited, key)
    end
  end

  defp owned(record, agents) do
    prefixes =
      Enum.flat_map(agents, fn agent ->
        [@agents[agent].skills <> "/" | mcp_prefix(@agents[agent].mcp)] ++
          List.wrap(@agents[agent][:plugin])
      end)

    record |> Map.keys() |> Enum.filter(&String.starts_with?(&1, prefixes)) |> Enum.sort()
  end

  defp mcp_prefix({:json, file}), do: [file <> "#"]
  defp mcp_prefix({:toml, file}), do: [file]
  defp mcp_prefix(nil), do: []

  defp report(state, kind, key), do: %{state | reports: [{kind, key} | state.reports]}

  defp tracked?(state, key), do: MapSet.member?(state.tracked, key |> String.split("#") |> hd())

  defp put(root, kind, key, wanted, state, action) do
    Store.write(root, kind, key, wanted)

    %{
      state
      | record: Map.put(state.record, key, Store.sha(kind, wanted)),
        changed: [{action, key} | state.changed]
    }
  end

  defp read_record(root, role) do
    case Store.read_json(Path.join(root, @records[role])) do
      %{"files" => files} -> files
      _ -> %{}
    end
  end

  defp write_record(root, role, record) when record == %{},
    do: File.rm(Path.join(root, @records[role]))

  defp write_record(root, role, record),
    do: Store.write_json(Path.join(root, @records[role]), %{"files" => record})
end
