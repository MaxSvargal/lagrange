[
  gates: [
    precommit: [
      :compile,
      :"deps.unlock",
      :format,
      {:test_hygiene, LagrangeGen.TestHygiene.Check},
      {:"restated deps", LagrangeGen.RestatedDeps.Check},
      {:"encapsulated libraries", LagrangeGen.Encapsulated.Check},
      {:append_only, Gatehouse.AppendOnly.Attributes},
      :sobelow,
      :quarantine
    ],
    prepush: [
      :compile,
      :"deps.unlock",
      :format,
      {:test_hygiene, LagrangeGen.TestHygiene.Check},
      {:"restated deps", LagrangeGen.RestatedDeps.Check},
      {:"encapsulated libraries", LagrangeGen.Encapsulated.Check},
      {:append_only, Gatehouse.AppendOnly.Attributes},
      :sobelow,
      :quarantine,
      :"test.affected"
    ]
  ],
  append_only: ["docs/agents/measurements.md", "openspec/lessons.tsv"],
  readonly: ["openspec/lessons.tsv"],
  sobelow: [projects: "."],
  tests: [
    sources: ["lib/**/*.ex"],
    tests: ["test/**/*_test.exs"],
    globals: ["config/*.exs", "mix.lock", "test/support/**"],
    lanes: LagrangeGen.Lanes
  ]
]
