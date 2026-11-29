# The source text rules `Gatehouse.SourceRules.Declared` runs in the
# `:source_rules` step on every gate (`testing/FR-1625`): each row is a check
# a test once made by reading the tree. Keys: `in:` globs, `match:` the regex a
# finding's line matches, `only:` the files that may match, `when:` and
# `unless:` regexes over the whole file, `code: true` for code lines only, and
# `message:` naming the requirement the row keeps.

# A connection of its own (`Postgrex.start_link`) works outside the test's
# sandbox, so the locks it takes reach every other test's transaction.
node_wide =
  ~r/File\.cd|Mix\.Tasks\.Lagrange\.Loop\.run|Gatehouse\.Config\.put_override|capture_io\(:stderr|Postgrex\.start_link/

loop_tests = ["packages/lagrange_loop/test/**/*_test.exs"]

[
  # The loop's test modules run side by side unless they touch what the whole
  # node shares, so its suite is not one serial queue of git-heavy tests.
  async_modules_alone: [
    in: loop_tests,
    match: ~r/^  use [\w.]+, async: false/m,
    unless: node_wide,
    message:
      "runs alone but touches no node-wide state; make it `async: true` (`testing/FR-1625`)"
  ],
  async_modules_shared: [
    in: loop_tests,
    match: ~r/^  use [\w.]+, async: true/m,
    when: node_wide,
    message:
      "changes the working directory, the node's config, stderr or opens its own connection; make it `async: false` (`testing/FR-1625`)"
  ]
]
