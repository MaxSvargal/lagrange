defmodule Mix.Tasks.Gatehouse.Openspec.Skills do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Installs the shipped skills for Claude Code and Cursor"
  @moduledoc """
  Copies every skill shipped in `priv/claude_plugin/skills/` into the
  folders Claude Code and Cursor read, and, at project scope once the
  loop's mix task loads, adds the `lagrange-loop` MCP entry to
  `.mcp.json` and `.cursor/mcp.json`. What it writes is recorded in
  `.gatehouse/skills.json`; a file it did not write, or one edited since,
  is reported and left, and the run exits non-zero.

      mix gatehouse.openspec.skills --agents claude,cursor
      mix gatehouse.openspec.skills --agents cursor --scope user
      mix gatehouse.openspec.skills --agents claude,cursor --check
      mix gatehouse.openspec.skills --agents claude,cursor --uninstall

  `--scope project` (the default) writes under the current directory,
  `--scope user` under the home directory. With both agents in a scope
  only `.claude/skills/` is written: Cursor reads it too.
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.SkillsInstall

  @impl Mix.Task
  def run(argv) do
    {opts, _, invalid} =
      OptionParser.parse(argv,
        strict: [agents: :string, scope: :string, check: :boolean, uninstall: :boolean]
      )

    if invalid != [], do: Mix.raise("unknown options: #{inspect(invalid)}")

    agents = parse_agents(opts[:agents] || "claude")
    scope = parse_scope(opts[:scope] || "project")

    mode = parse_mode(opts)
    Mix.Task.run("loadpaths")

    result =
      SkillsInstall.run(mode,
        root: if(scope == :user, do: System.user_home!(), else: File.cwd!()),
        agents: agents,
        scope: scope,
        source: Path.join(:code.priv_dir(:gatehouse_openspec), "claude_plugin/skills"),
        loop?: Mix.Task.get("lagrange.loop") != nil
      )

    print(mode, result)
  end

  defp parse_mode(opts) do
    cond do
      opts[:check] && opts[:uninstall] -> Mix.raise("--check and --uninstall exclude each other")
      opts[:check] -> :check
      opts[:uninstall] -> :uninstall
      true -> :install
    end
  end

  defp print(mode, result) do
    for {action, key} <- result.changed, do: Mix.shell().info("#{action} #{key}")
    if mode != :check, do: Enum.each(result.notes, fn note -> Mix.shell().info(note) end)
    if result.changed == [] and mode == :install, do: Mix.shell().info("skills: nothing to write")

    case result.reports do
      [] ->
        if mode == :check, do: Mix.shell().info("skills: no drift")

      reports ->
        Mix.raise(
          "skills: #{length(reports)} left as found\n" <>
            Enum.map_join(reports, "\n", fn {kind, key} -> "  #{kind} #{key}" end)
        )
    end
  end

  defp parse_agents(text) do
    known = Map.new(SkillsInstall.agents(), &{Atom.to_string(&1), &1})

    for name <- String.split(text, ",", trim: true) do
      Map.get(known, String.trim(name)) ||
        Mix.raise("unknown agent #{inspect(name)}; known: #{Enum.join(Map.keys(known), ", ")}")
    end
  end

  defp parse_scope("project"), do: :project
  defp parse_scope("user"), do: :user
  defp parse_scope(other), do: Mix.raise("unknown scope #{inspect(other)}; use project or user")
end
