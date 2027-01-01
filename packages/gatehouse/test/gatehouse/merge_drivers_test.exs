defmodule Gatehouse.MergeDriversTest do
  @moduledoc """
  `coding-loop/FR-358/S1` -- ticks on both sides of a `tasks.md` merge both kept.
  `coding-loop/FR-358/S2` -- a reworded task still conflicts.
  `coding-loop/FR-358/S3` -- a generated snapshot is its writer's output on the merged tree.
  `coding-loop/FR-2690` -- a gettext catalog merges by msgctxt and msgid.
  `coding-loop/FR-2691` -- a product's `merge_writers:` task rewrites its generated file.
  """
  # protects: coding-loop/FR-358
  # protects: coding-loop/FR-2690
  # protects: coding-loop/FR-2691
  # protects: landing/FR-017
  use ExUnit.Case, async: true

  alias Gatehouse.MergeDrivers
  alias Gatehouse.MergeDrivers.Po
  alias Gatehouse.PackageSurface.Api

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks "openspec/changes/c/tasks.md"

  defp git(repo, args) do
    System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args],
      cd: repo,
      stderr_to_stdout: true
    )
  end

  defp git!(repo, args) do
    {out, 0} = git(repo, args)
    String.trim(out)
  end

  defp put(repo, rel, text) do
    path = Path.join(repo, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp commit(repo, branch, files) do
    git!(repo, ["switch", "-q", "-C", branch, "main"])
    for {rel, text} <- files, do: put(repo, rel, text)
    git!(repo, ["add", "-A"])
    git!(repo, ["commit", "-q", "-m", branch])
  end

  defp repo(repo, attributes, files) do
    git!(repo, ~w(init -q -b main))
    put(repo, ".gitattributes", attributes)
    for {rel, text} <- files, do: put(repo, rel, text)
    git!(repo, ["add", "-A"])
    git!(repo, ["commit", "-q", "-m", "base"])

    ebin = Path.dirname(:code.which(MergeDrivers))
    script = Path.expand("../../priv/tasks_merge.exs", __DIR__)
    MergeDrivers.register(repo, script)
    git!(repo, ["config", "merge.tasks.driver", "elixir -pa #{ebin} #{script} %O %A %B %P %L"])
    repo
  end

  defp tasks(one, two) do
    "## 1. Work\n\n- [#{one}] 1.1 Write the first test\n- [#{two}] 1.2 Write the second test\n"
  end

  @tag scenario: "coding-loop/FR-358/S1"
  test "a tick on each side keeps both ticks", %{tmp_dir: dir} do
    repo = repo(dir, "#{@tasks} merge=tasks\n", %{@tasks => tasks(" ", " ")})
    commit(repo, "a", %{@tasks => tasks("x", " ")})
    commit(repo, "b", %{@tasks => tasks(" ", "x")})

    assert {_, 0} = git(repo, ~w(merge -q --no-edit a))
    assert git!(repo, ["diff", "--name-only", "--diff-filter=U"]) == ""
    assert File.read!(Path.join(repo, @tasks)) == tasks("x", "x")
  end

  @tag scenario: "coding-loop/FR-358/S2"
  test "a task reworded on both sides stays in conflict", %{tmp_dir: dir} do
    repo = repo(dir, "#{@tasks} merge=tasks\n", %{@tasks => tasks(" ", " ")})
    commit(repo, "a", %{@tasks => String.replace(tasks("x", " "), "first test", "first tests")})
    commit(repo, "b", %{@tasks => String.replace(tasks(" ", " "), "first test", "one test")})

    assert {_, status} = git(repo, ~w(merge -q --no-edit a))
    assert status != 0
    assert git!(repo, ["diff", "--name-only", "--diff-filter=U"]) == @tasks
    text = File.read!(Path.join(repo, @tasks))
    assert text =~ "<<<<<<<"
    assert text =~ "first tests"
    assert text =~ "one test"
  end

  @tag scenario: "coding-loop/FR-358/S2"
  test "the driver keeps the ticked side only for a line that differs in its box alone" do
    base = tasks(" ", " ")
    assert MergeDrivers.tasks(base, tasks("x", " "), tasks(" ", "x")) == {:ok, tasks("x", "x")}

    reworded = String.replace(tasks("x", " "), "first", "1st")
    assert {:conflict, text} = MergeDrivers.tasks(base, reworded, tasks(" ", "x"))
    assert text =~ "<<<<<<< ours"
    assert text =~ "1st"
  end

  @tag scenario: "coding-loop/FR-358/S1"
  test "a tick that adds its notes under the task merges with a tick on the next task" do
    base = tasks(" ", " ")
    ours = String.replace(tasks("x", " "), "first test\n", "first test\n  Fault-injection: a\n")
    theirs = String.replace(tasks(" ", "x"), "second test\n", "second test\n  Caught-by: b\n")

    assert MergeDrivers.tasks(base, ours, theirs) ==
             {:ok,
              "## 1. Work\n\n- [x] 1.1 Write the first test\n  Fault-injection: a\n" <>
                "- [x] 1.2 Write the second test\n  Caught-by: b\n"}
  end

  @tag scenario: "coding-loop/FR-358/S2"
  test "a task ticked on both sides with different notes stays in conflict" do
    base = tasks(" ", " ")
    ours = String.replace(tasks("x", " "), "first test\n", "first test\n  Note: a\n")
    theirs = String.replace(tasks("x", " "), "first test\n", "first test\n  Note: b\n")

    assert {:conflict, text} = MergeDrivers.tasks(base, ours, theirs)
    assert text =~ "Note: a" and text =~ "Note: b"
  end

  defp source(funs) do
    """
    defmodule Pkg.Api do
      @moduledoc "The API."
      @moduledoc tier: :public
    #{Enum.map_join(funs, "\n", &"  def #{&1}, do: :ok")}
    end
    """
  end

  @tag scenario: "coding-loop/FR-358/S3"
  test "a snapshot both sides changed is its writer's output on the merged tree", %{
    tmp_dir: dir
  } do
    pkg = Path.join(dir, "pkg")
    File.mkdir_p!(Path.join(pkg, "lib"))
    File.write!(Path.join(pkg, "lib/one.ex"), source(["base"]))
    base_snapshot = Api.render(pkg)

    repo =
      repo(dir, "pkg/api.snapshot merge=regenerate\n", %{"pkg/api.snapshot" => base_snapshot})

    File.write!(Path.join(pkg, "lib/one.ex"), source(["base", "left"]))
    left = Api.render(pkg)
    commit(repo, "a", %{"pkg/lib/one.ex" => source(["base", "left"]), "pkg/api.snapshot" => left})

    two =
      "defmodule Pkg.Two do\n  @moduledoc \"Two.\"\n  @moduledoc tier: :public\n  def right, do: :ok\nend\n"

    commit(repo, "b", %{"pkg/lib/one.ex" => source(["base"]), "pkg/lib/two.ex" => two})
    put(repo, "pkg/api.snapshot", Api.render(pkg))
    git!(repo, ["commit", "-q", "-a", "-m", "snapshot"])
    before = git!(repo, ~w(rev-parse HEAD))

    assert {_, 0} = git(repo, ~w(merge -q --no-edit a))
    assert MergeDrivers.regenerate(repo, before) == :ok

    merged = File.read!(Path.join(repo, "pkg/api.snapshot"))
    assert merged == Api.render(pkg)
    assert merged =~ "Pkg.Api.left/0"
    assert merged =~ "Pkg.Two.right/0"
    assert git!(repo, ~w(status --porcelain)) == ""
    assert length(String.split(git!(repo, ~w(rev-list --parents -n 1 HEAD)))) == 3
  end

  @tag scenario: "coding-loop/FR-358/S3"
  @tag scenario: "landing/FR-017/S3"
  test "text beside a generated region merges, and conflicts when both sides change it", ctx do
    page = &"#{&1}\n<!-- ash-derived:start -->\n#{&2}\n<!-- ash-derived:end -->\n#{&3}\n"
    repo = repo(ctx.tmp_dir, "*.md merge=regenerate\n", %{"p.md" => page.("top", "old", "end")})
    commit(repo, "a", %{"p.md" => page.("top of a", "a", "end")})
    commit(repo, "c", %{"p.md" => page.("top of c", "c", "end")})
    commit(repo, "b", %{"p.md" => page.("top", "b", "end of b")})

    assert {_, 0} = git(repo, ~w(merge -q --no-edit a))
    assert File.read!(Path.join(repo, "p.md")) == page.("top of a", "old", "end of b")

    assert {_, 1} = git(repo, ~w(merge -q --no-edit c))
    assert git!(repo, ["diff", "--name-only", "--diff-filter=U"]) == "p.md"
  end

  test "a regenerate path with no writer fails naming it", %{tmp_dir: dir} do
    repo = repo(dir, "gen.txt merge=regenerate\n", %{"gen.txt" => "a\n"})
    before = git!(repo, ~w(rev-parse HEAD))
    commit(repo, "a", %{"gen.txt" => "b\n"})

    assert {:error, message} = MergeDrivers.regenerate(repo, before)
    assert message =~ "gen.txt"
    assert message =~ "merge_writers:"
  end

  @po "priv/gettext/ru/LC_MESSAGES/ui.po"
  @header ~s(msgid ""\nmsgstr ""\n"Language: ru\\n")

  defp po(entries) do
    blocks = for {id, str} <- entries, do: ~s(#, elixir-autogen\nmsgid "#{id}"\nmsgstr "#{str}")
    Enum.join([@header | blocks], "\n\n") <> "\n"
  end

  @tag scenario: "coding-loop/FR-2690/S1"
  test "entries each side added or changed alone merge by msgid, sorted", %{tmp_dir: dir} do
    repo = repo(dir, "priv/gettext/**/*.po merge=po\n", %{@po => po(Save: "Save", Open: "")})
    commit(repo, "a", %{@po => po(Save: "Save", Open: "Otkryt", Close: "Zakryt")})
    commit(repo, "b", %{@po => po(Save: "Sokhranit", Open: "", Add: "Dobavit")})

    assert {_, 0} = git(repo, ~w(merge -q --no-edit a))
    assert git!(repo, ["diff", "--name-only", "--diff-filter=U"]) == ""

    assert File.read!(Path.join(repo, @po)) ==
             po(Add: "Dobavit", Close: "Zakryt", Open: "Otkryt", Save: "Sokhranit")
  end

  @tag scenario: "coding-loop/FR-2690/S2"
  test "a msgid both sides changed differently stays marked, the rest merges", %{tmp_dir: dir} do
    repo = repo(dir, "priv/gettext/**/*.po merge=po\n", %{@po => po(Save: "", Open: "")})
    commit(repo, "a", %{@po => po(Save: "Sokhranit", Open: "Otkryt")})
    commit(repo, "b", %{@po => po(Save: "Zapisat", Open: "")})

    assert {_, status} = git(repo, ~w(merge -q --no-edit a))
    assert status != 0
    assert git!(repo, ["diff", "--name-only", "--diff-filter=U"]) == @po
    text = File.read!(Path.join(repo, @po))
    assert text =~ ~s(<<<<<<< ours\n#, elixir-autogen\nmsgid "Save"\nmsgstr "Zapisat"\n=======)
    assert text =~ ~s(msgstr "Sokhranit"\n>>>>>>> theirs)
    assert text =~ ~s(msgid "Open"\nmsgstr "Otkryt")
  end

  @tag scenario: "coding-loop/FR-2690/S3"
  test "a msgid both sides changed alike is kept once, and msgctxt keys apart" do
    base = po(Save: "")
    same = po(Save: "Sokhranit")
    assert Po.merge(base, same, same) == {:ok, same}

    ctxt = ~s(msgctxt "menu"\nmsgid "Save"\nmsgstr "Menyu")
    theirs = String.trim_trailing(base) <> "\n\n" <> ctxt <> "\n"
    assert {:ok, text} = Po.merge(base, same, theirs)
    assert text == String.trim_trailing(same) <> "\n\n" <> ctxt <> "\n"
  end

  @tag scenario: "coding-loop/FR-2690/S1"
  test "a catalog under any path, .po or .pot, merges by msgid with the unanchored attributes",
       %{tmp_dir: dir} do
    nested = "apps/web/priv/gettext/ru/LC_TABLES/ui.po"
    pot = "apps/web/priv/gettext/ui.pot"

    repo =
      repo(dir, "*.po merge=po\n*.pot merge=po\n", %{nested => po(Save: ""), pot => po(Save: "")})

    commit(repo, "a", %{nested => po(Save: "", Open: "Otkryt"), pot => po(Save: "", Open: "")})
    commit(repo, "b", %{nested => po(Save: "", Close: "Zakryt"), pot => po(Save: "", Close: "")})

    assert {_, 0} = git(repo, ~w(merge -q --no-edit a))
    assert File.read!(Path.join(repo, nested)) == po(Close: "Zakryt", Open: "Otkryt", Save: "")
    assert File.read!(Path.join(repo, pot)) == po(Close: "", Open: "", Save: "")
  end

  @tag scenario: "coding-loop/FR-2690/S1"
  test "a moved reference comment and a drifted header are no conflict, the msgstr change wins" do
    ref = fn line, str -> ~s(#: lib/ui.ex:#{line}\nmsgid "Save"\nmsgstr "#{str}") end
    file = fn head, block -> head <> "\n\n" <> block <> "\n" end
    base = file.(@header, ref.(1, ""))
    ours = file.(@header <> ~s(\n"X: 1\\n"), ref.(5, "Sokhranit"))
    theirs = file.(@header <> ~s(\n"X: 2\\n"), ref.(9, ""))

    assert Po.merge(base, ours, theirs) == {:ok, ours}
    swapped = file.(@header <> ~s(\n"X: 2\\n"), ref.(5, "Sokhranit"))
    assert Po.merge(base, theirs, ours) == {:ok, swapped}
  end

  @tag scenario: "coding-loop/FR-2690/S2"
  test "a side that does not parse takes git's text merge" do
    assert {:conflict, text} = Po.merge(po(Save: ""), "msgstr \"a\"\n", "msgstr \"b\"\n")
    assert text =~ "<<<<<<< ours"
  end

  @writer ~s|File.write!("gen.txt", Enum.map_join(Enum.sort(Path.wildcard("src/*.txt")), &File.read!/1))|

  @tag scenario: "coding-loop/FR-2691/S1"
  test "a file merge_writers names is rewritten by its task on the merged tree", %{tmp_dir: dir} do
    config = inspect(merge_writers: [{"gen.txt", ["run", "--no-mix-exs", "-e", @writer]}])

    repo =
      repo(dir, "gen.txt merge=regenerate\n", %{
        ".gatehouse.exs" => config,
        "src/a.txt" => "a\n",
        "gen.txt" => "a\n"
      })

    commit(repo, "a", %{"src/b.txt" => "b\n", "gen.txt" => "a\nb\n"})
    commit(repo, "c", %{"src/c.txt" => "c\n", "gen.txt" => "a\nc\n"})
    before = git!(repo, ~w(rev-parse HEAD))

    assert {_, 0} = git(repo, ~w(merge -q --no-edit a))
    assert MergeDrivers.regenerate(repo, before) == :ok

    assert File.read!(Path.join(repo, "gen.txt")) == "a\nb\nc\n"
    assert git!(repo, ~w(status --porcelain)) == ""
    assert length(String.split(git!(repo, ~w(rev-list --parents -n 1 HEAD)))) == 3
  end

  @tag scenario: "coding-loop/FR-2691/S2"
  test "a writer that fails stops the regeneration naming it", %{tmp_dir: dir} do
    config = inspect(merge_writers: [{"*.gen", ["run", "--no-mix-exs", "-e", "System.halt(3)"]}])
    repo = repo(dir, "*.gen merge=regenerate\n", %{".gatehouse.exs" => config, "x.gen" => "a\n"})
    before = git!(repo, ~w(rev-parse HEAD))
    commit(repo, "a", %{"x.gen" => "b\n"})

    assert {:error, message} = MergeDrivers.regenerate(repo, before)
    assert message =~ "mix run --no-mix-exs -e System.halt(3)"
    assert message =~ "exited 3"
  end
end
