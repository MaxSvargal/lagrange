[
  gates: [
    precommit: [
      :compile,
      :"deps.unlock",
      :format,
      {:test_hygiene, LagrangeGen.TestHygiene.Check},
      {:"restated deps", LagrangeGen.RestatedDeps.Check},
      {:"encapsulated libraries", LagrangeGen.Encapsulated.Check},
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
      :sobelow,
      :quarantine,
      :"test.affected"
    ]
  ],
  sobelow: [projects: "."],
  tests: [
    sources: ["lib/**/*.ex"],
    tests: ["test/**/*_test.exs"],
    globals: ["config/*.exs", "mix.lock", "test/support/**"],
    lanes: LagrangeGen.Lanes
  ]
]
