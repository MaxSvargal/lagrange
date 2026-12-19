defmodule Mix.Tasks.Gatehouse.Openspec.Skills do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Installs the shipped skills for agent harnesses"
  @moduledoc """
  Copies the skills of `priv/claude_plugin/skills/` into each harness's
  skills folder (`claude`, `cursor`, `codex`, `agents`), one copy per
  folder. `--role loop` (the default) installs the skills declared under
  `skills: [only: [...]]` of `.gatehouse.exs`, all when none are, recorded
  in `.gatehouse/skills.json`. `--role operator` installs the other skills
  and the `lagrange-loop` MCP entry as local-only files, recorded in
  `.gatehouse/skills.local.json` and listed in `.git/info/exclude`; for
  `claude` it also enables the gatehouse-openspec plugin in
  `.claude/settings.local.json`, and where the estate names a loop host for
  this repository the MCP entry is `ssh HOST 'cd ~/loops/NAME && mix
  lagrange.loop mcp'`. A
  foreign, edited or tracked target is left and the run exits non-zero.

      mix gatehouse.openspec.skills --agents claude
      mix gatehouse.openspec.skills --role operator --agents claude,codex
      mix gatehouse.openspec.skills --agents claude,cursor --check
      mix gatehouse.openspec.skills --agents claude,cursor --uninstall

  `--scope user` writes under the home directory instead of the current one.
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.SkillsInstall

  @impl Mix.Task
  def run(argv) do
    {opts, _, invalid} =
      OptionParser.parse(argv,
        strict: [
          agents: :string,
          scope: :string,
          role: :string,
          check: :boolean,
          uninstall: :boolean
        ]
      )

    if invalid != [], do: Mix.raise("unknown options: #{inspect(invalid)}")

    agents = parse_agents(opts[:agents] || "claude")
    scope = parse_scope(opts[:scope] || "project")
    role = parse_role(opts[:role] || "loop")

    mode = parse_mode(opts)
    Mix.Task.run("loadpaths")

    result =
      SkillsInstall.run(mode,
        root: if(scope == :user, do: System.user_home!(), else: File.cwd!()),
        agents: agents,
        role: role,
        declared: SkillsInstall.declared(Gatehouse.Config.root()),
        scope: scope,
        source: Path.join(:code.priv_dir(:gatehouse_openspec), "claude_plugin/skills"),
        loop?: Mix.Task.get("lagrange.loop") != nil,
        host: SkillsInstall.loop_host(Gatehouse.Estate.locate(File.cwd!()))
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

  defp parse_role("loop"), do: :loop
  defp parse_role("operator"), do: :operator
  defp parse_role(other), do: Mix.raise("unknown role #{inspect(other)}; use loop or operator")

  defp parse_scope("project"), do: :project
  defp parse_scope("user"), do: :user
  defp parse_scope(other), do: Mix.raise("unknown scope #{inspect(other)}; use project or user")
end
