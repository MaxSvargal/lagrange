[
  skip_defaults: true,
  tools: [
    {:compile, "mix gatehouse.step compile"},
    {:deps_unlock, "mix gatehouse.step deps.unlock", deps: [:compile]},
    {:format, "mix gatehouse.step format", deps: [:compile]},
    {:quarantine, "mix gatehouse.step quarantine", deps: [:compile]}
  ]
]
