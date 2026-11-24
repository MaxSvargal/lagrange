# protects: monitoring-console/FR-029 Russian text lives only in the console's Russian catalogue
defmodule LagrangeConsole.RussianTextAllowanceTest do
  use ExUnit.Case, async: true

  @repo Path.expand("../../../..", __DIR__)
  @line "msgstr \"\u0414\u043E\u0431\u0440\u044B\u0439 \u0434\u0435\u043D\u044C\"\n"

  @files [
    "apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/default.po",
    "apps/lagrange_console/lib/lagrange_console_web/live/overview_live.ex",
    "apps/lagrange_console/priv/gettext/default.pot",
    "apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/notes.txt",
    "apps/other_app/priv/gettext/ru/LC_MESSAGES/default.po"
  ]

  @tag :tmp_dir
  @tag scenario: "monitoring-console/FR-029/S3"
  test "Russian is allowed only in the console's Russian catalogue", %{tmp_dir: dir} do
    {_, 0} = System.cmd("git", ["init", "-q", dir])
    File.cp!(Path.join(@repo, ".gatehouse.exs"), Path.join(dir, ".gatehouse.exs"))

    for rel <- @files do
      path = Path.join(dir, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, @line)
    end

    named =
      dir
      |> Gatehouse.Text.findings()
      |> Enum.map(& &1.file)
      |> Enum.filter(&String.starts_with?(&1, "apps/"))
      |> Enum.sort()

    assert named == [
             "apps/lagrange_console/lib/lagrange_console_web/live/overview_live.ex",
             "apps/lagrange_console/priv/gettext/default.pot",
             "apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/notes.txt",
             "apps/other_app/priv/gettext/ru/LC_MESSAGES/default.po"
           ]
  end
end
