[
  gates: [
    precommit: [:compile, :"deps.unlock", :format, :quarantine],
    prepush: [
      :compile,
      :"deps.unlock",
      :format,
      :quarantine,
      :"test.affected",
      {:openspec, Gatehouse.OpenSpec}
    ]
  ],
  tests: [
    sources: ["lib/**/*.ex"],
    tests: ["test/**/*_test.exs"],
    globals: ["config/*.exs", "mix.lock"]
  ],
  bookkeeping: [
    kinds: [keyed: ["**/test.ceiling", "**/complexity.ceiling"], scalar: ["**/*.ceiling"]]
  ],
  extensions: [Gatehouse.OpenSpec],
  openspec: [root: "openspec", trees: ["."]]
]
