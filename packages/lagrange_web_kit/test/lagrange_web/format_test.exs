defmodule LagrangeWeb.FormatTest do
  @moduledoc """
  One date form across the Studio (`build-the-studio-from-one-ui-kit`,
  visible change 2): `LagrangeWeb.Format`.
  """
  use ExUnit.Case, async: true

  alias LagrangeWeb.Format

  @at ~U[2026-09-26 14:05:59Z]

  @tag subject: "LagrangeWeb.Format/day-day-month-name-year"
  test "a day is day, month name, year" do
    assert Format.date(~D[2026-09-26]) == "26 September 2026"
    assert Format.date(@at) == "26 September 2026"
  end

  @tag subject: "LagrangeWeb.Format/moment-adds-minute-utc"
  test "a moment adds the minute in UTC" do
    assert Format.moment(@at) == "26 September 2026, 14:05 UTC"
  end

  @tag subject: "LagrangeWeb.Format/month-names-go-through-gettext"
  test "month names go through gettext" do
    Gettext.with_locale(LagrangeWeb.Gettext, "en", fn ->
      assert Format.date(~D[2026-01-02]) == "2 January 2026"
    end)
  end
end
