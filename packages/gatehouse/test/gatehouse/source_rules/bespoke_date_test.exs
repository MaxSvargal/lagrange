defmodule Gatehouse.SourceRules.BespokeDateTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir),
    do: SourceRules.findings([SourceRules.BespokeDate], dir, "bespoke_date", config_root: dir)

  @tag scenario: "verification/FR-1339/S1"
  test "a hand-formatted date in web lib is named with LagrangeWeb.Format", %{tmp_dir: dir} do
    put(
      dir,
      ".gatehouse.exs",
      ~s([source_rules: [bespoke_date: [sources: ["apps/*_web/lib/**/*.ex", "apps/*_web/lib/**/*.heex"]]]])
    )

    put(
      dir,
      "apps/shop_web/lib/shop_web/orders_live.ex",
      "defmodule ShopWeb.OrdersLive do\n  def day(at), do: Calendar.strftime(at, \"%b %-d, %Y\")\nend\n"
    )

    put(
      dir,
      "apps/shop_web/lib/shop_web/orders.html.heex",
      "<p>{Calendar.strftime(@at, \"%F\")}</p>\n"
    )

    put(dir, "apps/shop/lib/shop/export.ex", "Calendar.strftime(at, \"%F\")\n")

    assert [heex, live] = findings(dir)
    assert %{file: "apps/shop_web/lib/shop_web/orders.html.heex", line: 1} = heex
    assert %{file: "apps/shop_web/lib/shop_web/orders_live.ex", line: 2} = live
    assert live.message =~ "LagrangeWeb.Format.date/1 or moment/1"
  end

  @tag scenario: "verification/FR-1339/S2"
  test "a moduledoc or a comment naming strftime is not a finding", %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", ~s([source_rules: [bespoke_date: [sources: ["lib/**/*.ex"]]]]))

    put(dir, "lib/shop_web/days.ex", """
    defmodule ShopWeb.Days do
      @moduledoc \"\"\"
      Never Calendar.strftime(at, "%F").
      \"\"\"
      # Calendar.strftime(at)
      def day(at), do: LagrangeWeb.Format.date(at)
    end
    """)

    assert findings(dir) == []
  end
end
