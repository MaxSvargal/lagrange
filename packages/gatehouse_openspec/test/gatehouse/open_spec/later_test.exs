defmodule Gatehouse.OpenSpec.LaterTest do
  # protects: a {later: TARGET} names where its task goes, and the archive moves it there (verification/FR-10632, verification/FR-10633)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.{Later, Roadmap, Status, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp open(root, id, yaml, tasks) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
    put(root, "openspec/changes/#{id}/tasks.md", tasks)
  end

  defp findings(root),
    do: Status.marker_findings(Tree.load(root, Gatehouse.OpenSpec.settings(root)))

  defp held(root) do
    config(root, [])
    put(root, "docs/measurements.md", "# Measurements\n")

    open(
      root,
      "c17",
      "status: approved\n",
      """
      ## 1. Build

      - [x] 1.1 Build it {no-behavior: fixture}
      - [ ] 1.2 {later: docs/measurements.md a day of 178 under the rule} Record MEASURED load5.
      - [ ] 1.3 Reconcile with the register
        {later: c40 needs the live source}
      """
    )

    open(root, "c40", "status: approved\ndepends_on: [c17]\n", "## 1. Use\n\n- [ ] 1.1 Use it\n")
  end

  @tag scenario: "verification/FR-10632/S1"
  test "verification/FR-10632/S1 a later tag names a change or a file", %{tmp_dir: root} do
    held(root)
    assert findings(root) == []

    open(
      root,
      "c18",
      "status: approved\n",
      "- [ ] 1.1 Probe {later: v3}\n- [x] 1.2 Done {later: v3}\n"
    )

    assert [%{message: message}] = findings(root)
    assert message =~ "1.1 Probe"
    assert message =~ "names no open change and no file"

    changes = "openspec/changes"
    assert Later.target("c40 reason", root, changes) == {:change, "c40"}
    assert Later.target("`docs/measurements.md`", root, changes) == {:doc, "docs/measurements.md"}
    assert Later.target("../etc/passwd", root, changes) == nil
    assert Later.target("archive", root, changes) == nil
  end

  @tag scenario: "verification/FR-10633/S1"
  test "verification/FR-10633/S1 the archive moves every later task to its target",
       %{tmp_dir: root} do
    held(root)
    assert %{state: :startable} = Enum.find(Roadmap.build(root).changes, &(&1.id == "c40"))

    saved = Later.move(root, "c17")

    source = File.read!(Path.join(root, "openspec/changes/c17/tasks.md"))

    assert source =~
             "- [x] 1.2 Record MEASURED load5. {no-behavior: moved to docs/measurements.md}"

    assert source =~ "- [x] 1.3 Reconcile with the register {no-behavior: moved to c40}"
    refute source =~ "{later:"

    assert File.read!(Path.join(root, "openspec/changes/c40/tasks.md")) ==
             "## 1. Use\n\n- [ ] 1.1 Use it\n\n## 2. Moved from c17\n\n" <>
               "- [ ] 2.1 Reconcile with the register (from c17 1.3)\n"

    assert File.read!(Path.join(root, "docs/measurements.md")) ==
             "# Measurements\n\n## Moved from c17\n\n- [ ] Record MEASURED load5. (from c17 1.2)\n"

    Later.restore(saved)
    assert File.read!(Path.join(root, "openspec/changes/c17/tasks.md")) =~ "{later: c40"
    assert File.read!(Path.join(root, "docs/measurements.md")) == "# Measurements\n"
  end

  @tag scenario: "verification/FR-10633/S3"
  test "verification/FR-10633/S3 a moved task takes its person file along", %{tmp_dir: root} do
    held(root)
    action = "Recommended: run it\nBlast-radius: contained\nCommand: true\n\nTask 1.4.\n"
    put(root, "openspec/changes/c17/person/001-run-it.md", action)
    put(root, "openspec/changes/c17/person/002-apply-it.patch", "Recommended: apply\n")
    put(root, "openspec/changes/c40/person/001-run-it.md", "c40's own\n")

    File.write!(
      Path.join(root, "openspec/changes/c17/tasks.md"),
      """
      - [ ] 1.4 Run `person/001-run-it.md` {later: c40}
        {person: person/001-run-it.md}
      - [ ] 1.5 Apply it {later: c40} {person: person/002-apply-it.patch}
      """,
      [:append]
    )

    saved = Later.move(root, "c17")
    target = File.read!(Path.join(root, "openspec/changes/c40/tasks.md"))

    assert target =~
             "- [ ] 2.2 Run `person/002-run-it.md` (from c17 1.4)\n  {person: person/002-run-it.md}\n"

    assert target =~ "{person: person/003-apply-it.patch} (from c17 1.5)"

    person = &Path.join([root, "openspec/changes", &1, "person", &2])
    assert File.read!(person.("c40", "001-run-it.md")) == "c40's own\n"
    moved = File.read!(person.("c40", "002-run-it.md"))
    assert String.starts_with?(moved, action)
    assert moved =~ "from task 1.4 of `c17`"
    assert File.read!(person.("c40", "003-apply-it.patch")) == "Recommended: apply\n"
    assert File.read!(person.("c17", "001-run-it.md")) == action

    Later.restore(saved)
    assert File.ls!(Path.dirname(person.("c40", "x"))) == ["001-run-it.md"]
  end

  @tag scenario: "verification/FR-10633/S2"
  test "verification/FR-10633/S2 a change with other open work moves nothing", %{tmp_dir: root} do
    held(root)

    File.write!(
      Path.join(root, "openspec/changes/c17/tasks.md"),
      "- [ ] 1.1 Open\n- [ ] 1.2 Then {later: c40}\n",
      [:append]
    )

    assert Later.move(root, "c17") == []
  end
end
