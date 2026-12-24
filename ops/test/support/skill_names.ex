defmodule Ops.SkillNames do
  @moduledoc """
  The name check of `coding-loop/FR-121`, run over every `lagrange-*` skill
  of the plugin (`verification/FR-1060`): each loop tool and mix task a
  skill's files name exists, each `lagrange-NAME` and `openspec-NAME` skill
  name is a skill directory of the plugin, and each `references/NAME.md` a
  file names exists beside the skill that names it, or beside the skill a
  `SKILL/references/NAME.md` path or a "skill `SKILL`, " prefix names.

  A failure names the skill, the name and the file that names it.
  """

  alias Gatehouse.RawFile

  @skill_name ~r/(?<![\w\/.-])((?:lagrange|openspec)-[a-z][a-z0-9]*(?:-[a-z0-9]+)*)/
  @reference ~r/(?<![\w.-])(?:skill `((?:lagrange|openspec)-[a-z0-9-]+)`,?\s+`)?(?:((?:lagrange|openspec)-[a-z0-9-]+)\/)?references\/([\w-]+\.md)/

  @doc """
  The failures of every `lagrange-*` skill under the first of
  `skill_roots`; every root's skill directories count as the plugin's
  skills. The host commands a `lagrange_host` role ships under `root`
  (`files/lagrange-NAME`, such as `lagrange-prepush`) share the prefix and
  count too. `loop` is the loop's server module, whose tools win over the
  drafts once it loads.
  """
  def plugin_failures([skills | _] = skill_roots, root, loop) do
    known =
      for dir <- skill_roots, name <- File.ls!(dir), into: host_commands(root), do: name

    # Read once per call: every skill checks against the same specs and changes.
    named = named(root, loop)

    for name <- Enum.sort(File.ls!(skills)),
        String.starts_with?(name, "lagrange-"),
        skill = Path.join(skills, name),
        failure <-
          named_failures(skill, named) ++
            skill_name_failures(skill, known) ++ reference_failures(skill, skills),
        do: "#{name}: #{failure}"
  end

  defp host_commands(root) do
    root
    |> Path.join("packages/lagrange_host/priv/ansible/roles/*/files/lagrange-*")
    |> RawFile.wildcard()
    |> MapSet.new(&Path.basename/1)
  end

  @doc "The loop tools and mix tasks `skill` names that do not exist (`coding-loop/FR-121`)."
  def name_failures(skill, root, loop), do: named_failures(skill, named(root, loop))

  defp named(root, loop),
    do: %{
      tools: tool_list(root, loop),
      aliases: root_aliases(root),
      defined: package_tasks(root),
      open: open_change_text(root)
    }

  defp named_failures(skill, named),
    do: loop_failures(skill, named.tools) ++ mix_failures(skill, named)

  defp skill_name_failures(skill, known) do
    servers = server_names(skill)

    for {file, text} <- skill_files(skill),
        [name] <- Regex.scan(@skill_name, text, capture: :all_but_first),
        name not in known,
        name not in servers,
        uniq: true do
      "skill `#{name}` named in #{file} is no skill directory of the plugin"
    end
  end

  # An MCP server's name (`mcp__NAME__tool`) is not a skill's.
  defp server_names(skill) do
    for {_file, text} <- skill_files(skill),
        [name] <- Regex.scan(~r/mcp__([a-z][a-z0-9-]*)__/, text, capture: :all_but_first),
        into: MapSet.new(),
        do: name
  end

  defp reference_failures(skill, skills) do
    for {file, text} <- skill_files(skill),
        match <- Regex.scan(@reference, text, capture: :all_but_first),
        {owner, name} = owner(match, skill, skills),
        not RawFile.regular?(Path.join([owner, "references", name])),
        uniq: true do
      "#{Path.relative_to(Path.join([owner, "references", name]), skills)} named in #{file} does not exist"
    end
  end

  defp owner(["", "", name], skill, _skills), do: {skill, name}
  defp owner([prose, path, name], _skill, skills), do: {Path.join(skills, prose <> path), name}

  defp tool_list(root, loop) do
    cond do
      not Code.ensure_loaded?(loop) ->
        {:drafts, draft_loop_names(root)}

      function_exported?(loop, :tools, 0) ->
        {:server, MapSet.new(loop.tools())}

      true ->
        {:error, "#{inspect(loop)} loads but exposes no tool list (tools/0)"}
    end
  end

  defp loop_failures(_skill, {:error, message}), do: [message]

  defp loop_failures(skill, {source, names}) do
    for {name, file} <- skill_loop_names(skill), name not in names do
      case source do
        :server ->
          "loop tool `#{name}` named in #{file} is not in the loop server's tool list"

        :drafts ->
          "loop tool `#{name}` named in #{file} is named by no coding-loop spec " <>
            "as `mix lagrange.loop #{name}` or by a requirement on the loop's MCP server"
      end
    end
  end

  defp skill_loop_names(skill) do
    named =
      for {file, text} <- skill_files(skill),
          re <- [~r/mix lagrange\.loop ([a-z][a-z_]*)/, ~r/mcp__lagrange-loop__([a-z][a-z_]*)/],
          [name] <- Regex.scan(re, text, capture: :all_but_first),
          do: {name, file}

    # references/tools.md writes each tool in command line form under its
    # `##` sections, apart from the mix commands section.
    reference =
      for section <- tools_sections(skill),
          not String.starts_with?(section, "## Mix"),
          [span] <- Regex.scan(~r/`([^`]+)`/, section, capture: :all_but_first),
          [word | _] = String.split(span),
          word =~ ~r/^[a-z][a-z_]*$/ and word != "mix",
          do: {word, "references/tools.md"}

    Enum.uniq(named ++ reference)
  end

  defp tools_sections(skill) do
    case RawFile.read(Path.join(skill, "references/tools.md")) do
      {:ok, text} ->
        text
        |> String.split(~r/^(?=## )/m)
        |> Enum.filter(&String.starts_with?(&1, "## "))

      {:error, :enoent} ->
        []
    end
  end

  @doc "Every loop tool a `coding-loop` requirement names, in any change or the archive."
  def draft_loop_names(root) do
    for {_id, text} <- requirements(root, "coding-loop"),
        name <- loop_names_in(text),
        into: MapSet.new(),
        do: name
  end

  defp loop_names_in(text) do
    named = Regex.scan(~r/mix lagrange\.loop ([a-z][a-z_]*)/, text, capture: :all_but_first)

    server =
      if text =~ ~r/MCP server|mix lagrange\.loop mcp|coding-loop\/FR-009\b/,
        do: Regex.scan(~r/`([a-z][a-z_]*)`/, text, capture: :all_but_first),
        else: []

    List.flatten(named ++ server)
  end

  defp mix_failures(skill, %{aliases: aliases, defined: defined, open: open}) do
    for {task, file} <- skill_mix_tasks(skill),
        Mix.Task.get(task) == nil,
        task not in aliases,
        task not in defined,
        not String.contains?(open, "mix #{task}") do
      "mix task `#{task}` named in #{file} is neither loaded, a root alias, " <>
        "nor named by an open change"
    end
  end

  defp skill_mix_tasks(skill) do
    for {file, text} <- skill_files(skill),
        [code] <- Regex.scan(~r/```.*?```|`[^`\n]+`/s, text, capture: :all),
        [task] <- Regex.scan(~r/\bmix ([a-z][\w.]*\w)/, code, capture: :all_but_first),
        uniq: true,
        do: {task, file}
  end

  # A task a package defines but ops does not load, as a product skill names
  # `lagrange_resource`'s tasks: the file name is the task name.
  defp package_tasks(root) do
    for path <- RawFile.wildcard(Path.join(root, "packages/*/lib/mix/tasks/*.ex")),
        into: MapSet.new(),
        do: Path.basename(path, ".ex")
  end

  defp root_aliases(root) do
    text = RawFile.read!(Path.join(root, "mix.exs"))
    [aliases] = Regex.run(~r/defp aliases do\n(.*?)\n  end/s, text, capture: :all_but_first)
    for [name] <- Regex.scan(~r/^\s+"?([\w.]+)"?: /m, aliases, capture: :all_but_first), do: name
  end

  # The proposals and requirement texts of the open changes. Scenarios are
  # left out: one may quote a mistyped name as its fixture.
  defp open_change_text(root) do
    changes = Path.join(root, "openspec/changes")
    proposals = RawFile.wildcard(Path.join(changes, "*/proposal.md"))
    specs = RawFile.wildcard(Path.join(changes, "*/specs/**/*.md"))

    Enum.map_join(proposals, "\n", &RawFile.read!/1) <>
      Enum.map_join(
        specs,
        "\n",
        &(&1 |> RawFile.read!() |> String.replace(~r/^#### Scenario.*?(?=^###|\z)/ms, ""))
      )
  end

  @doc "The requirements of one capability, from the archive and from every change, as `{id, body}`."
  def requirements(root, capability) do
    # A change's specs at their one depth, open or archived: a `**` from
    # `openspec/changes` lists every directory of every change, each a call
    # to the file server the suite's other cases wait on too.
    files =
      for glob <- [
            "openspec/specs/#{capability}/**/*.md",
            "openspec/changes/*/specs/#{capability}/**/*.md",
            "openspec/changes/archive/*/specs/#{capability}/**/*.md"
          ],
          file <- RawFile.wildcard(Path.join(root, glob)),
          do: file

    for file <- files,
        block <- file |> RawFile.read!() |> String.split(~r/^### Requirement:/m) |> Enum.drop(1),
        [id] <- [Regex.run(~r/`([a-z-]+\/FR-\d+)`/, block, capture: :all_but_first) || []] do
      body = block |> String.split(~r/^#### Scenario/m) |> hd()
      {id, String.replace(body, ~r/\s+/, " ")}
    end
  end

  defp skill_files(skill) do
    for path <- RawFile.wildcard(Path.join(skill, "**/*.md")),
        do: {Path.relative_to(path, skill), RawFile.read!(path)}
  end
end
