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
      {:framework_pin, LagrangeGen.FrameworkPin.Check},
      :"test.affected"
    ]
  ],
  githooks: [claim: "mix lagrange.loop claim --auto"],
  append_only: ["docs/agents/measurements.md", "openspec/lessons.tsv"],
  readonly: ["openspec/lessons.tsv"],
  sobelow: [projects: "."],
  tests: [
    sources: ["lib/**/*.ex"],
    tests: ["test/**/*_test.exs"],
    globals: ["config/*.exs", "test/support/**"],
    lanes: LagrangeGen.Lanes
  ]
]
