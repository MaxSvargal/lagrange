[
  gates: [
    precommit: [:compile, :"deps.unlock", :format, :quarantine, :graph],
    prepush: [
      :compile,
      :"deps.unlock",
      :format,
      :quarantine,
      :graph,
      :connection,
      :"test.affected"
    ]
  ],
  tests: [
    sources: ["lib/**/*.ex"],
    tests: ["test/**/*_test.exs"],
    globals: ["config/*.exs", "mix.lock"]
  ],
  brief: [trees: [{".", "lib/my_app"}], tests: "test/my_app"],
  graph: [
    root: "lib/my_app",
    namespace: MyApp,
    contexts: [
      {"MyApp", [exports: []]},
      {"Notes", [exports: []]},
      {"Summarize", [exports: [MyApp.Summarize]]}
    ]
  ]
]
