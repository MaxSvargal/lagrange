defmodule Gatehouse.DocLinksTest do
  # protects: verification/FR-1081, FR-1082: a relative link or anchor in an
  # agent-read doc that names nothing fails, and text that is no link does not.
  use ExUnit.Case, async: true

  alias Gatehouse.DocLinks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp project(root, files, config \\ [docs: [links: ["docs/**/*.md"]]]) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    File.write!(Path.join(root, ".gatehouse.exs"), inspect(config, limit: :infinity))
    write(root, files)
    # What lives under `untracked/` stays untracked.
    {_, 0} = System.cmd("git", ["add", "-A", "--", ".", ":!untracked"], cd: root)
    root
  end

  defp write(root, files) do
    for {rel, body} <- files do
      path = Path.join(root, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end
  end

  defp found(root, opts \\ []),
    do: for(f <- DocLinks.findings(root, opts), do: {f.file, f.line, f.message})

  defp where(found), do: for({file, line, _message} <- found, do: {file, line})

  @tag scenario: "verification/FR-1081/S1"
  test "a link to a missing file fails, naming the doc, the line and the target", %{
    tmp_dir: root
  } do
    project(root, %{
      "docs/agents/a.md" =>
        "# A\n\nSee [the method](../METHODOLOGY.md) and [b](b.md).\n\n" <>
          "[with anchor](b.md#b), [with query](b.md?plain=1), [spaced](with%20space.md)\n" <>
          "![shot](b.md) and <b.md> and [t](b.md \"title\")\n",
      "docs/agents/b.md" => "# B\n",
      "docs/agents/with space.md" => "# Spaced\n"
    })

    assert [{"docs/agents/a.md", 3, message}] = found(root)
    assert message =~ "`../METHODOLOGY.md`"
  end

  @tag scenario: "verification/FR-1081/S1"
  test "a reference definition, a rooted link and a link out of the root are read", %{
    tmp_dir: root
  } do
    project(root, %{
      "docs/agents/a.md" =>
        "[ref]: ../gone.md\n[ok]: b.md \"Title\"\n[^1]: a footnote, not a link\n" <>
          "[rooted](/docs/agents/b.md) [rooted gone](/docs/nope.md) [out](../../../x.md)\n",
      "docs/agents/b.md" => "# B\n"
    })

    assert where(found(root)) == [
             {"docs/agents/a.md", 1},
             {"docs/agents/a.md", 4},
             {"docs/agents/a.md", 4}
           ]
  end

  @tag scenario: "verification/FR-1081/S2"
  test "text that is not a relative link is skipped, and the one real link is read", %{
    tmp_dir: root
  } do
    project(root, %{
      "docs/agents/a.md" => """
      # A
      [web](https://example.com/missing.md) [mail](mailto:a@example.com) [protocol](//example.com/x)
      ```md
      [fenced](nope-fence.md)
      ```
      ~~~
      [tilde](nope-tilde.md)
      ~~~
      Inline `[code](nope-code.md)` and ``[double](nope-double.md)`` text.
      <!-- [comment](nope-comment.md) -->
      <!--
      [multi](nope-multi.md)
      -->
      After the comment [kept](nope-real.md) <!-- [again](nope-again.md) -->
      """
    })

    assert [{"docs/agents/a.md", 14, message}] = found(root)
    assert message =~ "`nope-real.md`"
  end

  @tag scenario: "verification/FR-1081/S3"
  test "a directory resolves and an ignored file does not", %{tmp_dir: root} do
    project(root, %{
      ".gitignore" => "_build/\n",
      "untracked/u.md" => "# U\n",
      "packages/x/lib.ex" => "defmodule X do\nend\n",
      "_build/log.md" => "# Log\n",
      "docs/agents/d.md" =>
        "[dir](../../packages/x) [slash](../../packages/x/) [ignored](../../_build/log.md)\n" <>
          "[untracked](../../untracked/u.md) [root](../..)\n"
    })

    assert [{"docs/agents/d.md", 1, message}] = found(root)
    assert message =~ "`../../_build/log.md`"
  end

  @tag scenario: "verification/FR-1081/S3"
  test "nothing is read without docs: [links:], and a default fills the gap", %{tmp_dir: root} do
    project(root, %{"docs/agents/a.md" => "[gone](gone.md)\n"}, [])

    assert found(root) == []
    assert [{"docs/agents/a.md", 1, _}] = found(root, globs: ["docs/**/*.md"])

    File.write!(Path.join(root, ".gatehouse.exs"), "[docs: [links: [\"none/**/*.md\"]]]")
    assert found(root, globs: ["docs/**/*.md"]) == []
  end

  @tag scenario: "verification/FR-1083/S1"
  test "only: reads the listed docs and resolves against every file", %{tmp_dir: root} do
    project(root, %{
      "docs/agents/a.md" => "[b](b.md) [gone](gone.md)\n",
      "docs/agents/b.md" => "[also gone](gone.md)\n"
    })

    assert where(found(root)) == [{"docs/agents/a.md", 1}, {"docs/agents/b.md", 1}]
    assert where(found(root, only: ["docs/agents/a.md"])) == [{"docs/agents/a.md", 1}]
  end

  @tag scenario: "verification/FR-1082/S1"
  test "an anchor with no heading fails, and passes once the heading exists", %{tmp_dir: root} do
    project(root, %{
      "docs/agents/skills.md" => "Read [it](methodology.md#when-it-is-stuck).\n",
      "docs/agents/methodology.md" => "# Method\n\n## When it works\n"
    })

    assert [{"docs/agents/skills.md", 1, message}] = found(root)
    assert message =~ "`methodology.md#when-it-is-stuck`"
    assert message =~ "`#when-it-is-stuck`"

    File.write!(
      Path.join(root, "docs/agents/methodology.md"),
      "# Method\n\n## When it is stuck\n"
    )

    assert found(root) == []
  end

  @tag scenario: "verification/FR-1082/S2"
  test "slugs follow the rules of the host", %{tmp_dir: root} do
    project(root, %{
      "docs/agents/target.md" =>
        "# Target\n\n## A, B: c_d\n\ntext\n\n## Same\n\n## Same\n\n```md\n## Hidden\n```\n",
      "docs/agents/t.md" =>
        "[1](target.md#a-b-c_d)\n[2](target.md#same)\n[3](target.md#same-1)\n" <>
          "[4](target.md#same-2)\n[5](target.md#hidden)\n[6](target.md#Same)\n"
    })

    assert where(found(root)) == [{"docs/agents/t.md", 4}, {"docs/agents/t.md", 5}]
  end

  @tag scenario: "verification/FR-1082/S2"
  test "an explicit anchor, a linked heading, a code heading and a Unicode heading count", %{
    tmp_dir: root
  } do
    project(root, %{
      "docs/agents/x.md" => "# X\n",
      "docs/agents/target.md" =>
        "# Target\n\n<a id=\"custom-id\"></a>\n\n## See [the docs](x.md) now\n\n" <>
          "## `mix foo --bar`\n\n##   Spaced out   ##\n\n## Café au lait\n\n    ## indented code\n",
      "docs/agents/t.md" =>
        "[1](target.md#custom-id) [2](target.md#see-the-docs-now) [3](target.md#mix-foo---bar)\n" <>
          "[4](target.md#spaced-out) [5](target.md#café-au-lait) [6](target.md#indented-code)\n"
    })

    assert where(found(root)) == [{"docs/agents/t.md", 2}]
  end

  @tag scenario: "verification/FR-1082/S3"
  test "an in-page anchor and a non-markdown target", %{tmp_dir: root} do
    project(root, %{
      "lib/a.ex" => "defmodule A do\nend\n",
      "docs/agents/s.md" => "# Present\n\n[1](#missing) [2](#present) [3](../../lib/a.ex#L10)\n"
    })

    assert [{"docs/agents/s.md", 3, message}] = found(root)
    assert message =~ "`#missing`"
  end
end
