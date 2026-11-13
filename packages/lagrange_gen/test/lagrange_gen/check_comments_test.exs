defmodule Mix.Tasks.LagrangeGen.CheckCommentsTest do
  @moduledoc """
  `mix lagrange_gen.check_comments` refuses a template comment that speaks
  about the generator, a product's own pattern or a guide line, and passes
  comments that state a rule for the application.
  """
  # protects: platform/FR-217
  use ExUnit.Case, async: true

  alias Mix.Tasks.LagrangeGen.CheckComments

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "platform/FR-217/S1"
  @tag subject: "platform/FR-217/S1/a-comment-about-the-generator"
  test "a comment about the generator fails with its file, line and text", %{tmp_dir: dir} do
    write(
      dir,
      "lib/app/repo.ex",
      "defmodule App.Repo do\n  # materialized by the generator\nend\n"
    )

    write(
      dir,
      "lib/app_web/layouts/root.html.heex.eex",
      "<main>\n<%!--\n  kept in step with the scaffold\n--%>\n</main>\n"
    )

    error = assert_raise Mix.Error, fn -> CheckComments.run(["--root", dir]) end

    assert error.message =~ "lib/app/repo.ex:2: materialized by the generator"

    assert error.message =~
             "lib/app_web/layouts/root.html.heex.eex:3: kept in step with the scaffold"

    assert error.message =~ "Fix: at each file:line above, rewrite the comment"
  end

  @tag scenario: "platform/FR-217/S2"
  @tag subject: "platform/FR-217/S2/a-product-s-own-pattern-and-guide"
  test "a product's pattern and a repeated guide line both fail", %{tmp_dir: dir} do
    guide_line = "Every write goes through a code interface."
    assert String.length(guide_line) >= 40

    guide = Path.join(dir, "guide.md")
    File.write!(guide, "# Guide\n\n#{guide_line}\nShort line.\n")

    root = Path.join(dir, "base")

    write(root, "lib/app/orders.ex", """
    defmodule App.Orders do
      # See Shop.Builder
      # #{guide_line}
      # Short line.
    end
    """)

    error =
      assert_raise Mix.Error, fn ->
        CheckComments.run(["--root", root, "--forbid", "Shop\\.", "--guide", guide])
      end

    assert error.message =~ "lib/app/orders.ex:2: See Shop.Builder"
    assert error.message =~ "lib/app/orders.ex:3: #{guide_line}"
    refute error.message =~ "Short line."
  end

  @tag scenario: "platform/FR-217/S3"
  @tag subject: "platform/FR-217/S3/a-rule-for-the-application-passes"
  test "comments that state rules for the application pass", %{tmp_dir: dir} do
    write(dir, "lib/app/orders.ex", "# An order's total is a Decimal.\n")
    write(dir, "config/deploy.yaml", "# Secrets come from the environment.\n")
    write(dir, "assets/js/app.js", "// Hooks live in assets/js/hooks.\n")
    write(dir, "lib/app_web/page.html.heex.eex", "<%# A page renders one record. %>\n")

    assert CheckComments.run(["--root", dir]) == :ok
  end

  defp write(root, path, text) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end
end
