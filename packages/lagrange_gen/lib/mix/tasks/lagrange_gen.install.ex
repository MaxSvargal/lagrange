if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Install do
    use Boundary, classify_to: LagrangeGen
    @example "mix igniter.install lagrange_gen"
    @moduledoc """
    Gives a product on Lagrange the agent setup the Lagrange it resolved ships:
    a `usage_rules` configuration that builds the `lagrange-framework` skill,
    and `ash-framework` and `phoenix-framework` for a product that depends on
    them directly, from the dependencies' usage rules and syncs the OpenSpec skills of
    `gatehouse_openspec`; `AGENTS.md`, which says what the probe checks, with a
    `CLAUDE.md` that imports it; a `mise.toml` with the resolved Lagrange's
    pins and the `setup` task (`platform/FR-335`); and
    a `setup` alias of `deps.get` and `lagrange.setup`, which prepares the
    checkout and reports every gap (`platform/FR-336`); the `precommit`, `prepush` and `openspec.check` aliases
    those hooks run, in the `test` environment; the `gatehouse`,
    `gatehouse_openspec` and `lagrange_loop` dependencies beside the resolved `lagrange_gen`; a
    default `.gatehouse.exs`, whose gates hold the skills to their usage rules
    (`verification/FR-990`); and `/openspec/schemas` in `.gitignore`. What a
    product already configured stays as it is.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs the agent setup Lagrange ships into a product"

    use Igniter.Mix.Task

    @setup ["lagrange.setup"]
    @gates [
      precommit: "gatehouse.run precommit",
      prepush: "gatehouse.run prepush",
      "openspec.check": "gatehouse.openspec.check"
    ]
    @gatehouse_exs """
    [
      gates: [
        precommit: [
          :compile,
          :"deps.unlock",
          :format,
          {:"restated deps", LagrangeGen.RestatedDeps.Check},
          {:"encapsulated libraries", LagrangeGen.Encapsulated.Check},
          :quarantine,
          :usage_rules
        ],
        prepush: [
          :compile,
          :"deps.unlock",
          :format,
          {:"restated deps", LagrangeGen.RestatedDeps.Check},
          {:"encapsulated libraries", LagrangeGen.Encapsulated.Check},
          :quarantine,
          :usage_rules,
          :"test.affected"
        ]
      ],
      extensions: [Gatehouse.OpenSpec, LagrangeGen.GateDefaults],
      openspec: [root: "openspec", trees: ["."]]
    ]
    """
    @agents_md """
    # Agents

    ## The probe

    The probe drives the application as a visitor would and prints one JSON
    finding per fault. Its checks:

    - `navigation`: every page is reachable by links from `/`.
    - `link`: every link opens a page that answers.
    - `empty`: every page renders without error text before anything is saved.
    - `form`: every operation has its form, with a control for every required
      input, on a page the router serves.
    - `not_covered`: every control of a form has a label a person can read.
    - `submit`: a correctly filled form saves and the page shows what was saved;
      `blank` submits it with a required input left blank, which must be
      refused on the page, keeping what was typed.
    - `other_visitor`, `other_account`, `other_organization`: no one changes,
      deletes or reads another visitor's, person's or organization's rows.
    - `not_probed`: a relation of a form could not be probed, because every
      other owner's row is readable to the person; seed one they may not read.
    - `toggle`: a click on a toggle saves the flipped value, still set after a reload.
    - `delete`: a click on delete removes the row.
    - `role`: a person cannot run an operation their role does not allow.
    - `plan`: an operation does not run on a plan that does not grant it.

    Every finding says what the probe did and what the rule is: `tried` is the
    element it acted on and the event (`visit`, `follow`, `click`, `submit`, `read`),
    with the row and parameters when there were any; `expected` is the rule the
    result broke, in one sentence. Fix the application until the rule holds.

    ## The wiring check

    Before the probe runs, the wiring check reads the source and the router
    and prints one JSON finding per place a request cannot reach:

    - `route`: a form action or a link names a path no route serves.
    - `event`: a `phx-*` event has no handler.
    - `csrf`: a hand-written POST form has no CSRF token.
    - `required`: an input's HTML `required` disagrees with the resource.
    - `flash`: a page reads a flash key nothing writes.
    - `seed`: the seeds name a field the resource does not have.

    ## Organization rows

    An organization-scoped resource carries `Lagrange.Resource` and a
    `tenant_isolation` block, and the application depends on
    `lagrange_resource`. `mix ash.codegen` creates the row-level tenant
    policy in a migration, but the policy is not enforced in this
    application until the follow-up `enforce-row-security-in-generated-apps`
    lands; until then the policies and the `organization_id` filter keep
    organizations apart.
    """

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange_gen, example: @example}

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      config = usage_rules(&Igniter.Project.Deps.has_dep?(igniter, &1))

      igniter
      |> Igniter.Project.Deps.add_dep({:usage_rules, "~> 1.0", only: [:dev]}, on_exists: :skip)
      |> Igniter.Project.Deps.add_dep(gate_dep(:gatehouse), on_exists: :skip)
      |> Igniter.Project.Deps.add_dep(gate_dep(:gatehouse_openspec), on_exists: :skip)
      |> Igniter.Project.Deps.add_dep(gate_dep(:lagrange_loop), on_exists: :skip)
      |> Igniter.Project.MixProject.update(:project, [:usage_rules], fn
        nil -> {:ok, {:code, Sourceror.parse_string!(config)}}
        zipper -> {:ok, zipper}
      end)
      |> create_missing("AGENTS.md", @agents_md)
      |> create_missing("CLAUDE.md", "@AGENTS.md\n")
      |> mise_toml()
      |> Igniter.Project.TaskAliases.add_alias(:setup, ["deps.get"])
      |> then(
        &Enum.reduce(@setup, &1, fn task, acc ->
          Igniter.Project.TaskAliases.add_alias(acc, :setup, task, if_exists: :append)
        end)
      )
      |> then(
        &Enum.reduce(@gates, &1, fn {name, task}, acc ->
          acc
          |> Igniter.Project.TaskAliases.add_alias(name, [task])
          |> Igniter.Project.MixProject.update(:cli, [:preferred_envs, name], fn
            nil -> {:ok, {:code, :test}}
            zipper -> {:ok, zipper}
          end)
        end)
      )
      |> then(
        &if Igniter.exists?(&1, ".gatehouse.exs"),
          do: &1,
          else: Igniter.create_new_file(&1, ".gatehouse.exs", @gatehouse_exs)
      )
      |> Igniter.create_or_update_file(".gitignore", "/openspec/schemas\n", &ignore_schemas/1)
      |> Igniter.add_task("usage_rules.sync")
    end

    defp create_missing(igniter, path, contents) do
      if Igniter.exists?(igniter, path),
        do: igniter,
        else: Igniter.create_new_file(igniter, path, contents)
    end

    defp mise_toml(igniter) do
      case LagrangeGen.MiseToml.framework_path() do
        nil ->
          igniter

        path ->
          framework = File.read!(path)

          Igniter.create_or_update_file(
            igniter,
            "mise.toml",
            LagrangeGen.MiseToml.merge(nil, framework),
            &Rewrite.Source.update(
              &1,
              :content,
              LagrangeGen.MiseToml.merge(Rewrite.Source.get(&1, :content), framework)
            )
          )
      end
    end

    defp gate_dep(name) do
      packages = Path.dirname(Mix.Project.deps_paths()[:lagrange_gen] || File.cwd!())
      sibling = Path.join(packages, to_string(name))

      opts = [only: [:dev, :test], runtime: false]

      if File.regular?(Path.join(sibling, "mix.exs")),
        do: {name, "~> 0.1", [path: Path.relative_to_cwd(sibling)] ++ opts},
        else: {name, "~> 0.1", opts}
    end

    defp ignore_schemas(source) do
      content = Rewrite.Source.get(source, :content)

      if content |> String.split("\n") |> Enum.member?("/openspec/schemas"),
        do: source,
        else:
          Rewrite.Source.update(
            source,
            :content,
            String.trim_trailing(content) <> "\n/openspec/schemas\n"
          )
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

    defp usage_rules(direct?) do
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
