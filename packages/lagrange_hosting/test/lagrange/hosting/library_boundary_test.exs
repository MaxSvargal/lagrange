defmodule Lagrange.Hosting.LibraryBoundaryTest do
  @moduledoc """
  Lagrange.Hosting touches only the libraries' public interface (012 T036, T037, FR-004,
  SC-005, quickstart Scenario 8).

  ## Why a test rather than a convention

  `SC-006` is the thing this protects: a private module's body can change
  without the package's tests failing. That property is invisible until it is already
  broken — nothing in a compiler or a code review reliably notices the first
  reference to an internal, and by the time it matters the usage is load-bearing
  and the fix is expensive.

  ## Two checks, because the `Internal` namespace is not the boundary

  The obvious check is "no references to `ExSandbox.Internal.*`". It catches the
  easy case and misses the one that actually happens: a module that is private
  by the contract but does not *look* private, because nobody namespaced it. So
  the second check inverts the test — every `ExSandbox.*` and `AshSandbox.*`
  module the package names must appear on a public list.

  ## Two documents, one list

  Both libraries are published packages now, so both lists ship inside their
  own release as `priv/boundary.md` and are read here through
  `Application.app_dir(:ex_sandbox, "priv/boundary.md")` and
  `Application.app_dir(:ash_sandbox, "priv/boundary.md")` — the same call a
  third-party consumer would make, deliberately, rather than a repo-relative
  path into `deps/`. Reading it out of `deps/` would have passed against
  `ex_sandbox` 1.0.0, which shipped the document somewhere `app_dir/2` could not
  reach; this test is the thing that has to notice that.

  Neither document may name a library the other also names. Two tables for one
  library is two lists that can disagree, which is the drift the parser was
  written to remove.

  `FR-014`'s rule is that the **list** defines the boundary and the namespace is
  a convenience.

  ## Why this is still 568 lines of hand-rolled scanning

  `enforce-the-domain-graph` evaluated replacing this file with the `boundary`
  compiler and the answer is no, for reasons in that change's
  `scr/001-boundary-cannot-express-the-measured-graph.md`, which is accepted.
  Two findings in dependency source; the first still holds:

  * `Boundary.Checker.errors/2` calls `cycles/1` unconditionally
    (`deps/boundary/lib/boundary/checker.ex:12`) with no option to disable it.
    Both checks above would have to be declared on a boundary inside
    `apps/axonn`, and a boundary with `deps:` over Build, Design and Studio,
    the three domain pairs `mix gatehouse.graph` measures as mutually
    referencing, emits a `dependency cycle found` warning, which
    `--warnings-as-errors` turns into a red build.

  * `use Boundary` and `Spark.Dsl` both store their options in `@opts`
    (`deps/boundary/lib/boundary/definition.ex:26`,
    `deps/spark/lib/spark/dsl.ex:367`). `Lagrange.Domain` restores each library's
    options (`verification/FR-086`), so an L1 domain is both.

  `boundary` did land, in `apps/ash_sandbox` alone, where neither finding
  applies. It enforces a different and narrower rule there — that the library
  never references its host application — and it says nothing about the two
  checks below. This file is what enforces those.

  ⚠️ So: do not delete this test on the strength of "we have boundary now". The
  question was asked and the answer was recorded.
  """
  use ExUnit.Case, async: true

  # The public list is READ from each package's shipped boundary document, not restated here.
  #
  # ⚠️ It used to be restated -- two hand-kept `~w(...)` word lists that were a
  # second copy of the tables below -- and it drifted three times.
  #
  # ⚠️ The recorded objection to parsing was that "the table's brace-expanded
  # rows need a real parser, and a half-parser that silently skips a row it
  # cannot read would widen the boundary invisibly, which is worse than the
  # copy." That objection is correct, and it is this parser's specification:
  # `parse_public_interface!/1` RAISES on anything it does not fully understand.
  # It never rescues, never filters, never falls through to `_ -> []`. A row it
  # cannot read stops the suite naming the row verbatim, because the one failure
  # mode that would make this change worse than the copy is a row that widens
  # the boundary by being skipped in silence.
  # ⚠️ Both are read out of the installed application now, through
  # `Application.app_dir/2`. Labels rather than paths, because the packaged
  # document's real location is whatever `Application.app_dir/2` resolves to on
  # this machine, and a message quoting that is noise.
  @ex_sandbox_contract_label "ex_sandbox's shipped priv/boundary.md"
  @ash_sandbox_contract_label "ash_sandbox's shipped priv/boundary.md"

  # The document holds a THIRD table (`| Callback | Why it exists |`) that is not
  # a module table. Keying off the `## Public interface of ...` headings rather
  # than off "any markdown table" is what keeps it out.
  @heading_re ~r/^##\s+Public interface of\s+`([a-z_]+)`\s*$/
  @next_heading_re ~r/^#+\s/
  @header_re ~r/^\|\s*Module\s*\|\s*Purpose\s*\|\s*Stability\s*\|\s*$/
  @separator_re ~r/^\|[-\s:|]+\|\s*$/

  # Module cell fragments come in exactly three shapes.
  @plain_re ~r/^`([A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)*)`$/
  @brace_re ~r/^`([A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)*)\.\{([^{}]*)\}`$/
  @internal_re ~r/^anything under `([A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)*\.Internal)\.\*`$/
  @leaf_re ~r/^[A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)*$/

  @roots ["lib", "test"]

  defp repo_root do
    Path.expand("../../..", __DIR__)
  end

  defp source_files do
    Enum.flat_map(@roots, fn root ->
      repo_root() |> Path.join(root) |> Path.join("**/*.{ex,exs}") |> Path.wildcard()
    end)
    # This file names internals in its own assertions; excluding it keeps the
    # check from failing on its own text.
    |> Enum.reject(&(Path.basename(&1) == "library_boundary_test.exs"))
  end

  # -- the contract parser -----------------------------------------------------
  #
  # Every failure path below is a `raise`. That is the whole point: see the ⚠️ on
  # `@ex_sandbox_contract_label`/`@ash_sandbox_contract_label`. If you are
  # tempted to add a `rescue`, a `case ... _ -> []`,
  # or an `Enum.filter` that drops what does not match, you are re-creating the
  # invisible-widening failure this module exists to prevent.

  defp contract do
    ex_sandbox =
      parse_document!(package_contract_path(:ex_sandbox), @ex_sandbox_contract_label)

    ash_sandbox =
      parse_document!(package_contract_path(:ash_sandbox), @ash_sandbox_contract_label)

    overlap = ex_sandbox |> Map.keys() |> Enum.filter(&Map.has_key?(ash_sandbox, &1))

    if overlap != [] do
      raise """
      the same library has a `## Public interface of ...` table in BOTH documents:       #{inspect(overlap)}

      Two tables for one library is two lists that can disagree, which is the       drift this parser exists to remove. Whichever document is not the owner       should link to the other rather than restate it.
      """
    end

    Map.merge(ex_sandbox, ash_sandbox)
  end

  # ⚠️ Resolved through `Application.app_dir/2`, which is the call a consumer of
  # the published package has to make -- not a repo-relative path into `deps/`.
  #
  # The distinction is not pedantry. `ex_sandbox` 1.0.0 shipped this document
  # under `docs/`, where `tar tzf` found it and `app_dir/2` could not: Mix links
  # only `ebin` and `priv` into a built application. Reading it out of
  # `deps/ex_sandbox/` here would have passed against that release and proved
  # nothing about what an installed dependency exposes. Requiring 1.0.1 is the
  # point -- if this path stops resolving, the packaging regressed. Same
  # reasoning applies to `ash_sandbox` now that it ships the same way.
  defp package_contract_path(app) do
    Application.app_dir(app, "priv/boundary.md")
  end

  defp parse_document!(path, label) do
    if !File.exists?(path) do
      raise """
      #{label} does not exist.

      Resolved to: #{path}

      This means the package is either older than the release that first
      shipped `priv/boundary.md`, or was built without it. The boundary check
      cannot run against a list it cannot read, and it must not fall back to a
      copy -- a copy is what this parser replaced.
      """
    end

    path
    |> File.read!()
    |> parse_public_interface!(label)
  end

  defp boundary_error!(label, message) do
    raise "#{label}: " <> message
  end

  defp parse_public_interface!(text, label) do
    lines = String.split(text, "\n")

    headings =
      lines
      |> Enum.with_index()
      |> Enum.filter(fn {line, _index} -> Regex.match?(@heading_re, line) end)

    if headings == [] do
      boundary_error!(label, "no `## Public interface of ...` heading found")
    end

    Map.new(headings, fn {line, index} ->
      [_, library] = Regex.run(@heading_re, line)
      {library, parse_table!(lines, index, line, label)}
    end)
  end

  defp parse_table!(lines, heading_index, heading_line, label) do
    window =
      lines
      |> Enum.drop(heading_index + 1)
      |> Enum.take_while(&(not Regex.match?(@next_heading_re, &1)))

    header_index =
      Enum.find_index(window, &Regex.match?(@header_re, &1)) ||
        boundary_error!(label, """
        no `| Module | Purpose | Stability |` table under this heading:

            #{heading_line}
        """)

    separator = Enum.at(window, header_index + 1)

    if !(is_binary(separator) and Regex.match?(@separator_re, separator)) do
      boundary_error!(label, """
      the table under this heading has no `|---|---|---|` separator row:

          #{heading_line}

      the line after its header was:

          #{inspect(separator)}
      """)
    end

    rows =
      window
      |> Enum.drop(header_index + 2)
      |> Enum.take_while(&String.starts_with?(String.trim_leading(&1), "|"))

    if rows == [] do
      boundary_error!(label, """
      the table under this heading has a header but no data rows:

          #{heading_line}
      """)
    end

    Enum.reduce(rows, %{public: [], private: []}, fn row, acc ->
      {stability, modules} = parse_row!(row, label)
      Map.update!(acc, stability, &(&1 ++ modules))
    end)
  end

  defp parse_row!(line, label) do
    cells =
      line
      |> String.trim()
      |> String.trim_leading("|")
      |> String.trim_trailing("|")
      |> String.split("|")
      |> Enum.map(&String.trim/1)

    case cells do
      [module_cell, _purpose, stability_cell] ->
        stability = parse_stability!(stability_cell, line, label)
        {stability, parse_module_cell!(module_cell, stability, line, label)}

      other ->
        boundary_error!(label, """
        expected a three-cell `| Module | Purpose | Stability |` row, found #{length(other)} cells:

            #{line}
        """)
    end
  end

  defp parse_stability!(cell, line, label) do
    cond do
      String.starts_with?(cell, "Public") ->
        :public

      String.starts_with?(cell, "**Private") ->
        :private

      true ->
        boundary_error!(label, """
        the Stability cell #{inspect(cell)} begins with neither `Public` nor `**Private`:

            #{line}

        A row whose stability cannot be read is not skipped -- it would widen or
        narrow the boundary without anyone seeing it.
        """)
    end
  end

  defp parse_module_cell!(cell, stability, line, label) do
    cell
    |> split_top_level_commas!(line, label)
    |> Enum.flat_map(&parse_fragment!(&1, stability, line, label))
  end

  # Commas separate fragments, but a brace expansion contains commas of its own,
  # so the split has to respect brace depth. An unbalanced brace is an error
  # here rather than a fragment that happens not to match later, so the message
  # names the real problem.
  defp split_top_level_commas!(cell, line, label) do
    {fragments, current, depth} =
      cell
      |> String.graphemes()
      |> Enum.reduce({[], "", 0}, fn
        "{", {frags, cur, depth} -> {frags, cur <> "{", depth + 1}
        "}", {frags, cur, depth} -> {frags, cur <> "}", depth - 1}
        ",", {frags, cur, 0} -> {[cur | frags], "", 0}
        char, {frags, cur, depth} -> {frags, cur <> char, depth}
      end)

    if depth != 0 do
      boundary_error!(label, """
      unbalanced `{}` in the Module cell of this row:

          #{line}

      A brace expansion that does not close cannot be expanded, and expanding it
      partially would publish a shorter list than the document states.
      """)
    end

    [current | fragments]
    |> Enum.reverse()
    |> Enum.map(&String.trim/1)
  end

  defp parse_fragment!(fragment, stability, line, label) do
    cond do
      String.contains?(fragment, "{") -> expand_braces!(fragment, line, label)
      match = Regex.run(@plain_re, fragment) -> [Enum.at(match, 1)]
      Regex.match?(@internal_re, fragment) -> internal_wildcard!(stability, line, label)
      true -> unparseable_fragment!(fragment, line, label)
    end
  end

  defp expand_braces!(fragment, line, label) do
    case Regex.run(@brace_re, fragment) do
      [_, prefix, leaves] ->
        leaves
        |> String.split(",")
        |> Enum.map(&String.trim/1)
        |> expand_leaves!(prefix, line, label)

      nil ->
        unparseable_fragment!(fragment, line, label)
    end
  end

  defp expand_leaves!([], _prefix, line, label),
    do: boundary_error!(label, brace_yields_nothing(line))

  defp expand_leaves!(leaves, prefix, line, label) do
    Enum.map(leaves, fn leaf -> prefix <> "." <> valid_leaf!(leaf, line, label) end)
  end

  defp valid_leaf!("", line, label), do: boundary_error!(label, brace_yields_nothing(line))

  defp valid_leaf!(leaf, line, label) do
    if !Regex.match?(@leaf_re, leaf) do
      boundary_error!(label, """
      the brace expansion leaf #{inspect(leaf)} is not a module name:

          #{line}
      """)
    end

    leaf
  end

  defp brace_yields_nothing(line) do
    """
    the brace expansion in this row yields no modules:

        #{line}
    """
  end

  # Shape 3's wildcard names no concrete module, so it contributes none -- but it
  # is RECOGNISED rather than skipped, and it is only legal on a private row.
  # `anything under ...Internal.*` marked `Public` would make the whole namespace
  # public by accident, which is the widening this parser refuses to perform.
  defp internal_wildcard!(:private, _line, _label), do: []

  defp internal_wildcard!(:public, line, label) do
    boundary_error!(label, """
    an `anything under ... .Internal.*` fragment appears on a row whose Stability
    says `Public`:

        #{line}

    That would make an entire private namespace public by wildcard.
    """)
  end

  defp unparseable_fragment!(fragment, line, label) do
    boundary_error!(label, """
    the Module cell fragment #{inspect(fragment)} matches none of the three
    documented shapes (a backticked module, a brace expansion, or
    `anything under ` + a backticked `...Internal.*`):

        #{line}

    Skipping it would drop a module from the public list, and a module missing
    from the public list is reported as a boundary violation at its first
    legitimate use -- a check failing for the wrong reason.
    """)
  end

  defp public_modules do
    contract()
    |> Enum.flat_map(fn {_library, %{public: modules}} -> modules end)
    |> MapSet.new()
  end

  defp private_modules do
    contract()
    |> Enum.flat_map(fn {_library, %{private: modules}} -> modules end)
    |> MapSet.new()
  end

  # -- the source scan ---------------------------------------------------------

  # ⚠️ Documentation is not a reference, and conflating the two made this check
  # wrong in the direction that is easy to miss: too strict.
  #
  # `FR-004`'s rule is "no **calls** into private modules", and `SC-006` is what
  # this module's own moduledoc says it protects -- "a private module's body can
  # change without the package's tests failing". A `@doc` naming a private module
  # creates neither. Rename `ExSandbox.Hardening.Linux` and nothing here fails;
  # one sentence becomes stale, which is a documentation defect and not a
  # boundary breach.
  #
  # The case that forced this: `delegated_cli.ex`'s `@doc` for `port_options/3`
  # explains that `:cd` confines nothing, because tenant storage directories are
  # **siblings** under `ExSandbox.Hardening.Linux.storage_path/1`'s root, so `..`
  # reaches the others. That sentence is security-relevant and it is precise
  # *because* it names the private module -- `storage_path/1` is not an
  # `ExSandbox.Hardening` callback, so there is no public name for the thing the
  # hazard actually depends on. Forcing the prose to look away from it would
  # make the documentation vaguer to keep a test green.
  #
  # Only `@doc`/`@moduledoc`/`@typedoc` HEREDOCS are removed. Everything else --
  # code, `#` comments, ordinary strings -- is still scanned as raw text, so a
  # module named in a way the compiler never sees as an alias
  # (`String.to_atom("Elixir.ExSandbox.Hardening.Linux")`) is still caught. That
  # is why this stays a text scan rather than becoming an AST walk: the AST
  # would miss string-built names, and `alias ExSandbox.Hardening.{Linux, Mac}`
  # decomposes into `ExSandbox.Hardening` plus a bare `Linux`, which is a
  # fail-toward-green hole exactly where the check matters most.
  defp strip_doc_heredocs(body) do
    body
    |> String.split("\n")
    |> Enum.reduce({[], false}, fn line, {kept, in_doc?} ->
      cond do
        # Elixir ends a heredoc at a line whose only content is `"""`, so this
        # is the language's own rule rather than an approximation of it.
        in_doc? -> {kept, String.trim(line) != ~s(""")}
        Regex.match?(~r/^\s*@(module|type)?doc\s+(~[A-Za-z]\w*)?"""/, line) -> {kept, true}
        true -> {[line | kept], false}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
    |> Enum.join("\n")
  end

  defp referenced_modules(body) do
    ~r/\b((?:ExSandbox|AshSandbox)(?:\.[A-Z][A-Za-z0-9_]*)*)/
    |> Regex.scan(strip_doc_heredocs(body))
    |> Enum.map(fn [_, module] -> module end)
    |> Enum.uniq()
  end

  @tag subject: "Lagrange.Hosting/file-list-test-walks-not"
  test "the file list this test walks is not empty" do
    # Without this the whole module passes vacuously if the paths move.
    files = source_files()

    assert length(files) > 20,
           "expected to scan the package's sources; found #{length(files)} files"
  end

  @tag subject: "Lagrange.Hosting/stripping-documentation-leaves-code-still"
  test "stripping documentation leaves the code still scannable" do
    # The companion guard to the one above, and the one `strip_doc_heredocs/1`
    # makes necessary. Every check here is an EXCLUSION -- "no offenders" -- and
    # an exclusion over text that was accidentally emptied is green for free. A
    # stripper whose closing-delimiter rule were wrong could swallow the rest of
    # each file and every check below would pass while reading nothing.
    #
    # Asserted over the real corpus rather than a fixture: the failure being
    # guarded against is the stripper misbehaving on Axonn's actual sources.
    found =
      source_files()
      |> Enum.flat_map(&referenced_modules(File.read!(&1)))
      |> Enum.uniq()

    assert length(found) > 5,
           """
           Only #{length(found)} library modules found across #{length(source_files())} files: #{inspect(found)}.

           The package consumes these libraries, so its sources name them. Finding
           almost none means `strip_doc_heredocs/1` removed code rather than
           documentation, and every exclusion in this module is now vacuous.
           """
  end

  describe "the contract parser reads both public-interface tables" do
    # Same spirit as the two guards above, and necessary for the same reason:
    # the boundary check below is an EXCLUSION over a set read out of a
    # document, so a parser that read the document badly decides the check's
    # outcome. Reading too LITTLE is the dangerous direction the strictness
    # contract cannot catch on its own -- a table located but truncated raises
    # nothing, and the modules it failed to reach become offenders at their
    # first legitimate use, which is the same wrong-reason failure the hand-kept
    # copy produced. Asserting the counts are plausible is what catches it.
    @tag subject: "Lagrange.Hosting/both-tables-found"
    test "both tables are found" do
      assert contract() |> Map.keys() |> Enum.sort() == ["ash_sandbox", "ex_sandbox"]
    end

    @tag subject: "Lagrange.Hosting/each-table-yields-plausible-number"
    test "each table yields a plausible number of public modules" do
      # Floors, not exact counts: a new public row must not fail this guard, but
      # a parser reading a fraction of a table must. Counted from the document
      # on 2026-08-23: `ex_sandbox` yields 22 public modules (9 single rows, 10
      # from the `ExSandbox.Conformance.{...}` expansion, plus
      # `Conformance.Credentials.Probe`, `Egress.Allowlist`,
      # `Egress.HostAliases`). Recounted from `ash_sandbox`'s own packaged
      # document on 2026-09-10, after R-12's withdrawals were removed from the
      # list rather than merely left unresolvable: 7 (six `Template` modules
      # plus `EncryptedSecret`, none needing brace expansion). The floors sit
      # just under each.
      %{"ex_sandbox" => ex, "ash_sandbox" => ash} = contract()

      assert length(ex.public) >= 20,
             "ex_sandbox table yielded only #{length(ex.public)} public modules: #{inspect(ex.public)}"

      assert length(ash.public) >= 6,
             "ash_sandbox table yielded only #{length(ash.public)} public modules: #{inspect(ash.public)}"
    end

    @tag subject: "Lagrange.Hosting/brace-expanded-conformance-row-expanded"
    test "the brace-expanded conformance row is expanded, not dropped" do
      # The row that made a real parser necessary. Named explicitly because a
      # brace row is the one shape a naive scan would skip whole.
      public = public_modules()

      for leaf <- ~w(Lifecycle Reachability Reconciliation Credentials Isolation
                     Network ResourceLimits Execution Helpers Group) do
        assert MapSet.member?(public, "ExSandbox.Conformance." <> leaf),
               "brace expansion did not yield ExSandbox.Conformance.#{leaf}"
      end
    end

    @tag subject: "Lagrange.Hosting/private-rows-classified-private-not"
    test "the private rows are classified private, not merely absent" do
      # "Absent from the public set" and "read and classified private" are
      # different facts, and only the second proves the row was parsed at all. A
      # parser that stopped one row early would satisfy the first and fail this.
      private = private_modules()

      assert MapSet.member?(private, "ExSandbox.Application")
      assert MapSet.member?(private, "AshSandbox.Application")
      refute MapSet.member?(public_modules(), "ExSandbox.Application")
      refute MapSet.member?(public_modules(), "AshSandbox.Application")
    end
  end

  describe "the contract parser refuses what it cannot read" do
    # Without these the strictness contract is a claim rather than a check. The
    # fixtures are STRINGS: proving the parser raises must not require damaging
    # the real document.
    defp fixture(rows) do
      """
      # Contract: fixture

      ## Public interface of `ex_sandbox`

      | Module | Purpose | Stability |
      |---|---|---|
      #{rows}

      Trailing prose.
      """
    end

    @tag subject: "Lagrange.Hosting/unknown-stability-value-raises"
    test "an unknown Stability value raises" do
      assert_raise RuntimeError, ~r/begins with neither `Public` nor `\*\*Private`/, fn ->
        parse_public_interface!(
          fixture("| `ExSandbox.Thing` | Purpose | Semi-public |"),
          "fixture"
        )
      end
    end

    @tag subject: "Lagrange.Hosting/unparseable-module-cell-raises"
    test "an unparseable Module cell raises" do
      assert_raise RuntimeError, ~r/matches none of the three/, fn ->
        parse_public_interface!(
          fixture("| ExSandbox.Thing (no backticks) | Purpose | Public |"),
          "fixture"
        )
      end
    end

    @tag subject: "Lagrange.Hosting/brace-expansion-does-not-close"
    test "a brace expansion that does not close raises" do
      assert_raise RuntimeError, ~r/unbalanced `\{\}`/, fn ->
        parse_public_interface!(
          fixture("| `ExSandbox.Conformance.{A,B` | Purpose | Public |"),
          "fixture"
        )
      end
    end

    @tag subject: "Lagrange.Hosting/brace-expansion-yielding-no-leaves"
    test "a brace expansion yielding no leaves raises" do
      assert_raise RuntimeError, ~r/yields no modules/, fn ->
        parse_public_interface!(
          fixture("| `ExSandbox.Conformance.{}` | Purpose | Public |"),
          "fixture"
        )
      end
    end

    @tag subject: "Lagrange.Hosting/internal-wildcard-public-row-raises"
    test "an Internal wildcard on a Public row raises" do
      assert_raise RuntimeError, ~r/an entire private namespace public by wildcard/, fn ->
        parse_public_interface!(
          fixture("| anything under `ExSandbox.Internal.*` | Impl | Public |"),
          "fixture"
        )
      end
    end

    @tag subject: "Lagrange.Hosting/heading-whose-table-cannot-located"
    test "a heading whose table cannot be located raises" do
      assert_raise RuntimeError, ~r/no `\| Module \| Purpose \| Stability \|` table/, fn ->
        parse_public_interface!(
          """
          ## Public interface of `ex_sandbox`

          | Callback | Why it exists |
          |---|---|
          | `provision` | Lifecycle |
          """,
          "fixture"
        )
      end
    end

    @tag subject: "Lagrange.Hosting/header-no-data-rows-raises"
    test "a header with no data rows raises" do
      assert_raise RuntimeError, ~r/has a header but no data rows/, fn ->
        parse_public_interface!(
          """
          ## Public interface of `ex_sandbox`

          | Module | Purpose | Stability |
          |---|---|---|

          Prose.
          """,
          "fixture"
        )
      end
    end

    @tag subject: "Lagrange.Hosting/row-wrong-number-cells-raises"
    test "a row with the wrong number of cells raises" do
      assert_raise RuntimeError, ~r/expected a three-cell/, fn ->
        parse_public_interface!(fixture("| `ExSandbox.Thing` | Public |"), "fixture")
      end
    end

    @tag subject: "Lagrange.Hosting/callback-table-elsewhere-document-not"
    test "the callback table elsewhere in the document is not read as a module table" do
      # The real document holds `| Callback | Why it exists |` at ~line 106. It
      # sits under a `###` heading inside the ex_sandbox section, so the window
      # for a `## Public interface of ...` heading must stop at it. If it were
      # parsed, its rows would raise on their two cells -- so the fact that
      # `contract/0` returns at all is itself the proof.
      assert %{"ex_sandbox" => _, "ash_sandbox" => _} = contract()
    end
  end

  describe "no references to library internals (FR-004, SC-005)" do
    @tag subject: "Lagrange.Hosting/nothing-under-apps-axonn-apps-axonn-web-names-exsandbox"
    test "nothing under lib or test names ExSandbox.Internal.*" do
      offenders =
        for path <- source_files(),
            body = strip_doc_heredocs(File.read!(path)),
            String.contains?(body, "ExSandbox.Internal"),
            do: Path.relative_to(path, repo_root())

      assert offenders == [],
             "these files reference ExSandbox internals: #{inspect(offenders)}. " <>
               "An internal has no compatibility promise -- see contracts/boundary.md."
    end

    @tag subject: "Lagrange.Hosting/nothing-under-apps-axonn-apps-axonn-web-names-ashsandbox"
    test "nothing under lib or test names AshSandbox.Internal.*" do
      offenders =
        for path <- source_files(),
            body = strip_doc_heredocs(File.read!(path)),
            String.contains?(body, "AshSandbox.Internal"),
            do: Path.relative_to(path, repo_root())

      assert offenders == [],
             "these files reference AshSandbox internals: #{inspect(offenders)}"
    end
  end

  describe "only documented-public modules are referenced (T037, FR-014)" do
    @tag subject: "Lagrange.Hosting/every-library-module-axonn-names"
    test "every library module the package names appears on the public list" do
      # The check the Internal-namespace one misses: a module that is private by
      # the contract but public-looking because it was never namespaced.
      public = public_modules()

      offenders =
        for path <- source_files(),
            module <- referenced_modules(File.read!(path)),
            not MapSet.member?(public, module),
            do: {Path.relative_to(path, repo_root()), module}

      assert offenders == [],
             """
             The package references library modules that are not on the public list:

             #{Enum.map_join(offenders, "\n", fn {path, module} -> "  #{path}: #{module}" end)}

             Per FR-014 the list in contracts/boundary.md defines the boundary --
             a module is private unless it is named there, whether or not it is
             namespaced `Internal`. Either the module becomes public (a decision,
             with a compatibility promise attached) or the usage changes.
             """
    end
  end

  describe "the contract document names modules that exist" do
    @tag subject: "Lagrange.Hosting/every-module-list-exists"
    test "every module on the list exists" do
      # ⚠️ Keep this. It is the answer to the original objection to parsing --
      # "a test that reads its expectations out of the document under test
      # cannot detect the document being wrong". This is the check that can: it
      # runs against the compiled beam rather than against the document, so a
      # contract row naming a module that was renamed away (and would therefore
      # silently permit its replacement) fails here.
      missing =
        Enum.reject(public_modules(), fn name ->
          Code.ensure_loaded?(Module.concat([name]))
        end)

      # Empty since `005` T027 landed `ExSandbox.Mechanism.Beam`. Kept as a list
      # rather than deleted: it is where a module goes while its feature is in
      # flight, and the assertion below is what forces it to be emptied again.
      pending = []

      # ⚠️ Also empty now, and deliberately kept as its own list rather than
      # folded into `pending`. `AshSandbox.Plug`, `AshSandbox.Resource`,
      # `AshSandbox.Resource.Info`, and `AshSandbox.RunPolicy` were withdrawn
      # (R-12) while `ash_sandbox` still lived in this umbrella and its table
      # lived in the FROZEN `contracts/boundary.md`, which could not be amended
      # to drop them -- so this list carried the withdrawal until the table
      # could catch up. Now that `ash_sandbox` is a package of its own, its
      # `priv/boundary.md` is not frozen, and the corrected table (written at
      # extraction) simply does not list the four modules at all. There is
      # nothing left for this list to excuse.
      withdrawn = []

      assert Enum.sort(missing) == Enum.sort(pending ++ withdrawn),
             "public modules that do not exist: #{inspect(missing -- (pending ++ withdrawn))}"
    end
  end
end
