[
  inputs: [
    "mix.exs",
    ".gatehouse.exs",
    "config/*.exs",
    "ops/*.exs",
    "ops/{lib,test}/**/*.{ex,exs}"
  ],
  subdirectories: ["packages/*", "packages/*/priv/templates", "packages/lagrange_gen/priv/base"]
]
