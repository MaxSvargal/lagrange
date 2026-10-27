defmodule Axonn.Storage.SobelowRowsAreLiveTest do
  @moduledoc """
  No row in `SOBELOW-SKIPS.md` and no
  fingerprint in `.sobelow-skips` names a file or a line that no longer holds
  what it claims.

  ## Why this is worth a test rather than a habit

  `SOBELOW-SKIPS.md`'s own gate section records what happens without one: rows
  3-6 named `delegated_cli.ex:1287` and `:1302`, **lines that cannot exist** in
  a 278-line file, and nobody noticed for as long as the module split had been
  in. A skip file is a list of accepted risks; a row that points at the wrong
  line is an accepted risk nobody can re-audit, which is worse than no row at
  all because it reads like one that works.

  Sobelow itself cannot catch this. Its fingerprints are content hashes, so a
  stale entry simply stops matching and the finding comes back unskipped --
  into a report `mix precommit`, `mix prepush`, `.githooks/` and CI all do not
  run. The rot is silent by construction. What follows is the reading a person
  would do, done every run.

  ## The three questions

  1. **Does each fingerprint still sit on its expression?** The entry names the
     call sobelow flagged, so the named line must still contain it.
  2. **Does each fingerprint have a row?** Every `file:line` in
     `.sobelow-skips` must be named in `SOBELOW-SKIPS.md`. A fingerprint that
     arrives without its row is indistinguishable from a suppression, which is
     what that file's "Adding an entry" section already says.
  3. **Does each row point at real code?** Every `lib/....ex:N` a table row
     names -- the flagged site *and* the control line the row rests on -- must
     be a line that exists and is not blank.

  Only table rows are read for question 3. The "Re-marked entries" prose
  deliberately records the line numbers a mark **used** to have, and grading
  those would make an accurate history a failure.

  ## Fault injection

  MEASURED 2026-09-09, each applied and reverted:

  - row 2's site put back to `cli.ex:176`, the number it held before this
    change: red on question 2, naming `cli.ex:351` as a fingerprint no row
    mentions. This is the exact shape of the rot the module exists for.
  - the `.sobelow-skips` line for `filesystem.ex:226` pointed at `:225`
    instead: 2/4, red on question 1 (`:225` reads `defp create(path) do` and
    contains no `File.mkdir_p!`) and on question 2, which no row mentions
    `:225` to satisfy.

  Both mutants are one wrong integer, which is the whole failure mode: nothing
  about a stale row looks wrong, and that is why reading it by eye stopped
  working.
  """
  use ExUnit.Case, async: true
  # guards: sobelow skip rows and fingerprints point at code that still exists

  @root Path.join(__DIR__, "../../../..") |> Path.expand()
  @app "apps/axonn"
  @rows Path.join(@root, "#{@app}/SOBELOW-SKIPS.md")

  # Sobelow names the flagged call in a `Traversal.FileModule` description and
  # in no other, so the two remaining markers get the token that identifies
  # their expression by hand. A marker with no entry here is a marker this
  # module has never seen, and question 1 says so rather than passing it --
  # which it did for `Misc.BinToTerm` from the day row 28 was marked
  # (`plan-the-design-run` 2.x) until 3.1 moved the dossier and re-read it.
  @token_for_marker %{
    "DOS.BinToAtom" => "\#{",
    "Misc.BinToTerm" => "binary_to_term",
    "SQL.Query" => "Repo.query!",
    "Config.CSP" => "put_secure_browser_headers",
    "Config.Secrets" => "secret",
    "XSS.SendResp" => "send_resp",
    "XSS.ContentType" => "put_resp_content_type"
  }

  describe "the fingerprints in .sobelow-skips" do
    @tag subject: "Ops.Gates/each-still-sits-expression-entry"
    test "each still sits on the expression its entry names" do
      for {marker, description, path, line} <- fingerprints() do
        source = read_line!(path, line)
        token = token_for(marker, description)

        assert source =~ token,
               """
               #{path}:#{line} no longer contains #{inspect(token)}.
               The line reads: #{inspect(source)}
               Re-read the row in SOBELOW-SKIPS.md, confirm the control at its
               own line, then re-mark the single entry.
               """
      end
    end

    @tag subject: "Ops.Gates/each-named-row-sobelow-skips"
    test "each is named by a row in SOBELOW-SKIPS.md" do
      documented = File.read!(@rows)

      for {_marker, _description, path, line} <- fingerprints() do
        site = String.replace_prefix(path, "#{@app}/", "")

        assert documented =~ "#{site}:#{line}",
               """
               #{path}:#{line} is marked in .sobelow-skips and named nowhere in
               SOBELOW-SKIPS.md. A fingerprint without its row is a suppression.
               """
      end
    end
  end

  describe "the rows in SOBELOW-SKIPS.md" do
    @tag subject: "Ops.Gates/every-file-line-table-row"
    test "every file and line a table row names still exists" do
      for {path, line} <- cited_sites() do
        assert File.exists?(Path.join(@root, path)),
               "SOBELOW-SKIPS.md names #{path}, which does not exist"

        source = read_line!(path, line)

        refute String.trim(source) == "",
               "SOBELOW-SKIPS.md names #{path}:#{line}, which is a blank line"
      end
    end

    # Without this, deleting every table row from SOBELOW-SKIPS.md and every
    # line from .sobelow-skips would turn all three questions green.
    # The floor tracks the corpus, and drops only when a row is retired with a
    # reason. Task 3.11 took it from 20 to 15: `edit-the-project-as-source`
    # task 3.3 deleted every `File` call in `Axonn.Design.Materializer.Workspace`,
    # so rows 8-14's seven fingerprints had no expression left to sit on, and
    # `build/4` added two of its own. Tasks 3.6 and 3.9 then added three more,
    # taking it back to 18.
    @tag subject: "Ops.Gates/there-something-check"
    test "there is something to check" do
      assert length(fingerprints()) >= 18
      assert length(cited_sites()) >= 12
    end
  end

  defp fingerprints do
    for file <- [Path.join(@root, "#{@app}/.sobelow-skips") | package_skips()],
        project = Path.relative_to(Path.dirname(file), @root),
        entry <- String.split(File.read!(file), "\n", trim: true) do
      [reading, site, _hash] = String.split(entry, ",")
      [marker, description] = String.split(reading, ": ", parts: 2)
      [path, line] = String.split(site, ":")
      {marker, description, Path.join(project, path), String.to_integer(line)}
    end
  end

  defp package_skips,
    do: Path.wildcard(Path.join(@root, "packages/*/.sobelow-skips"), match_dot: true)

  defp token_for("Traversal.FileModule", description) do
    [_before, call, _after] = String.split(description, "`", parts: 3)
    call
  end

  defp token_for(marker, _description) do
    Map.fetch!(@token_for_marker, marker)
  end

  # Table rows only, and `lib/`-rooted paths only: a row writes the flagged
  # site in full and its control as a bare `cli.ex:298`, and only the first is
  # unambiguous enough to resolve.
  defp cited_sites do
    @rows
    |> File.read!()
    |> String.split("\n")
    |> Enum.filter(&String.starts_with?(&1, "|"))
    |> Enum.flat_map(&Regex.scan(~r{((?:packages/[\w-]+/)?lib/[\w./-]+\.exs?):(\d+)}, &1))
    |> Enum.map(fn [_match, path, line] ->
      {located(path), String.to_integer(line)}
    end)
    |> Enum.uniq()
  end

  defp located("packages/" <> _ = path), do: path

  defp located(path) do
    Enum.find(
      [
        Path.join(@app, path)
        | Enum.map(
            Path.wildcard(Path.join(@root, "packages/*")),
            &Path.join(Path.relative_to(&1, @root), path)
          )
      ],
      Path.join(@app, path),
      &File.exists?(Path.join(@root, &1))
    )
  end

  defp read_line!(path, line) do
    @root
    |> Path.join(path)
    |> File.stream!()
    |> Enum.at(line - 1, "")
  end
end
