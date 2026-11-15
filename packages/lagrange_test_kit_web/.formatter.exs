journey = [
  journey: 1,
  journey: 2,
  given: 1,
  actor: 1,
  visit: 1,
  visit: 2,
  fill: 1,
  fill: 2,
  press: 1,
  press: 2,
  answer: 1,
  answer: 2,
  expect: 1,
  expect: 2,
  act: 1,
  act: 2
]

[
  import_deps: [:ash, :phoenix],
  plugins: [Phoenix.LiveView.HTMLFormatter],
  inputs: ["{mix,.formatter}.exs", "{config,lib,test,test_kit}/**/*.{heex,ex,exs}"],
  locals_without_parens: journey,
  export: [locals_without_parens: journey]
]
