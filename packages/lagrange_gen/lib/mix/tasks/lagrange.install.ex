if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.Lagrange.Install do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange.install"
    @moduledoc """
    Gives a product on Lagrange the agent setup the Lagrange it resolved ships:
    a `usage_rules` configuration that builds the `lagrange-framework` skill,
    and `ash-framework` and `phoenix-framework` for a product that depends on
    them directly, from the dependencies' usage rules and syncs the OpenSpec skills of
    `gatehouse_openspec`; `AGENTS.md`, with a `CLAUDE.md` that imports it; and
    a `setup` alias that links the OpenSpec schemas and the git hooks of the
    resolved packages. Run it again after an upgrade: what a product already
    configured stays as it is, and the synced skills follow the new Lagrange.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs the agent setup Lagrange ships into a product"

    use Igniter.Mix.Task

    @setup ["gatehouse.openspec.schemas", "gatehouse.githooks"]

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange_gen, example: @example}

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      config = usage_rules(&Igniter.Project.Deps.has_dep?(igniter, &1))

      igniter
      |> Igniter.Project.Deps.add_dep({:usage_rules, "~> 1.0", only: [:dev]}, on_exists: :skip)
      |> Igniter.Project.MixProject.update(:project, [:usage_rules], fn
        nil -> {:ok, {:code, Sourceror.parse_string!(config)}}
        zipper -> {:ok, zipper}
      end)
      |> Igniter.create_new_file("AGENTS.md", "# Agents\n", on_exists: :skip)
      |> Igniter.create_new_file("CLAUDE.md", "@AGENTS.md\n", on_exists: :skip)
      |> Igniter.Project.TaskAliases.add_alias(:setup, ["deps.get"])
      |> then(
        &Enum.reduce(@setup, &1, fn task, acc ->
          Igniter.Project.TaskAliases.add_alias(acc, :setup, task, if_exists: :append)
        end)
      )
      |> Igniter.add_task("usage_rules.sync")
    end

    @third_party [
      ash: """
            "ash-framework": [
              description:
                "Use this skill working with Ash Framework or any of its extensions. Always consult this when making any domain changes, features or fixes.",
              usage_rules: [:ash, ~r/^ash_/]
            ],
      """,
      phoenix: """
            "phoenix-framework": [
              description:
                "Use this skill working with Phoenix Framework: the web layer, controllers, views and LiveViews.",
              usage_rules: [:phoenix, ~r/^phoenix_/]
            ],
      """
    ]

    @doc """
    The `usage_rules:` project configuration the task writes, with a skill for
    each of Ash and Phoenix that `direct?` says the product depends on directly:
    `usage_rules` reads only direct dependencies.
    """
    def usage_rules(direct?) do
      third_party = for {dep, skill} <- @third_party, direct?.(dep), do: skill

      """
      [
        file: "AGENTS.md",
        usage_rules: [{:usage_rules, sub_rules: []}],
        skills: [
          location: ".claude/skills",
          package_skills: [:gatehouse_openspec],
          build: [
      #{third_party}      "lagrange-framework": [
              description:
                "Use this skill building on Lagrange: pipelines and flows, checks, tools, seams, tenant-isolated Ash resources, the platform services, model access, the generators, payments and the test kit.",
              usage_rules: [~r/^lagrange_/]
            ]
          ]
        ]
      ]
      """
    end
  end
end
