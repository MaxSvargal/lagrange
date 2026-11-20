defmodule Ops.Gates.WebKitDrawsNothingTest do
  @moduledoc "`web-shell/FR-444`: the web kit draws and words nothing."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules
  alias Ops.Gates.SourceRules.WebKitDrawsNothing

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @lib "packages/lagrange_web_kit/lib/lagrange_web"

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp strays(dir, rule),
    do: dir |> SourceRules.findings(rule) |> Enum.reject(&is_nil(&1.line))

  @tag scenario: "web-shell/FR-444/S1"
  test "a component added to the kit fails the gate", %{tmp_dir: dir} do
    SourceRules.load()

    put(
      dir,
      "#{@lib}/badge.ex",
      "defmodule B do\n  def b(assigns) do\n    ~H\"<span/>\"\n  end\nend\n"
    )

    put(dir, "#{@lib}/pane.html.heex", "<div>pane</div>\n")

    assert [%{file: "#{@lib}/badge.ex", line: 3}] = strays(dir, "web_kit_draws_nothing")
    assert [%{file: "#{@lib}/pane.html.heex", line: 1}] = strays(dir, "web_kit_templates")
  end

  @tag scenario: "web-shell/FR-444/S2"
  test "a translated string added to the kit fails the gate", %{tmp_dir: dir} do
    SourceRules.load()

    put(
      dir,
      "#{@lib}/words.ex",
      "defmodule W do\n  def w, do: dgettext(\"studio\", \"Run\")\nend\n"
    )

    put(
      dir,
      "#{@lib}/quiet.ex",
      "defmodule Q do\n  @moduledoc \"\"\"\n  Calls gettext(\n  \"\"\"\n  def q, do: :ok\nend\n"
    )

    assert [%{file: "#{@lib}/words.ex", line: 2}] = strays(dir, "web_kit_draws_nothing")
  end

  @tag scenario: "web-shell/FR-444/S3"
  test "the kit is clean" do
    SourceRules.load()
    root = Path.expand("../../..", __DIR__)

    assert SourceRules.findings(root, "web_kit_draws_nothing") == []
    assert SourceRules.findings(root, "web_kit_templates") == []

    for {_file, reason} <- WebKitDrawsNothing.allowlist() do
      assert reason =~ ~r/^shared: \S|^[a-z0-9]+(-[a-z0-9]+)+$/
    end
  end
end
