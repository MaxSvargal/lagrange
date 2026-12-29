# The source text rules `Gatehouse.SourceRules.Declared` runs in the
# `:source_rules` step on every gate (`testing/FR-1625`): each row is a check
# a test once made by reading the tree. Keys: `in:` globs, `match:` the regex a
# finding's line matches, `only:` the files that may match, `when:` and
# `unless:` regexes over the whole file, `code: true` for code lines only, and
# `message:` naming the requirement the row keeps.

# A connection of its own (`Postgrex.start_link`) works outside the test's
# sandbox, so the locks it takes reach every other test's transaction; an
# `ALTER TABLE` inside the sandbox waits on every transaction that read the table.
# The code path, the logger's handlers and the environment belong to the whole node too,
# and so does the trace that counts the node's git processes.
node_wide =
  ~r/File\.cd|Mix\.Tasks\.Lagrange\.Loop\.run|Gatehouse\.Config\.put_override|capture_io\(:stderr|Postgrex\.start_link|ALTER TABLE|:code\.add_path|:logger\.\w+_handler\(|System\.(put|delete)_env\(|GIT_TRACE2_EVENT/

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
  ],
  # One hash in the engine, `Lagrange.Engine.Digest`.
  engine_one_hash: [
    in: ["packages/lagrange_engine/lib/lagrange/engine/**/*.ex"],
    match: ~r/:crypto\.hash/,
    only: ["packages/lagrange_engine/lib/lagrange/engine/digest.ex"],
    message: "hashes outside `Lagrange.Engine.Digest` (`engine/FR-404`)"
  ],
  # One module names the image provider's host.
  gemini_host: [
    in: ["packages/*/{lib,priv}/**/*.{ex,exs}"],
    match: ~r/generativelanguage\.googleapis\.com/,
    only: ["packages/lagrange_model_access/lib/lagrange_media/providers/gemini.ex"],
    exact: true,
    all: true,
    message: "names the Gemini host outside its provider (`model-access/FR-036`)"
  ],
  hosting_names_no_product: [
    in: ["packages/lagrange_hosting/lib/**/*.ex"],
    match: ~r/\bAx[o]nn(Web)?\./,
    all: true,
    message: "the hosting package names a product module (`testing/FR-1625`)"
  ],
  package_names_no_repo_path: [
    in: ["packages/*/lib/**/*.ex"],
    match: ~r/"(?!\/)[^"\n]*\bapps\/[a-z_*]/,
    all: true,
    message: "package source names an `apps/` path of this repository (`platform/FR-056`)"
  ],
  package_names_no_product_app: [
    in: ["packages/*/{lib,config}/**/*.{ex,exs}"],
    match: ~r/(?<![A-Za-z0-9_:]):ax[o]nn(_web|_admin)?(?![A-Za-z0-9_])/,
    all: true,
    message: "package source or config names a product OTP app (`platform/FR-057`)"
  ]
]
