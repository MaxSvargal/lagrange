# Each guard a canary product runs over its Lagrange dependency, with the
# Lagrange check that finds the same problem in Lagrange's own tree
# (testing/FR-1075). `test:` is the product's test file; `check:` is
# `{:test, path}` in this repository or `{:step, name}` of a gate.
[
  [
    product: :axonn,
    guard: "service_pin",
    test: "apps/axonn/test/promoted/service_pin_test.exs",
    check: {:test, "ops/test/gates/service_pins_test.exs"}
  ]
]
