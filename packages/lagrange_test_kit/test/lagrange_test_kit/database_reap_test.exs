defmodule LagrangeTestKit.DatabaseReapTest do
  @moduledoc """
  A run database whose pid reads as gone stays while its run holds its run lock or a
  backend is connected to it (`testing/FR-020`, `testing/FR-9175`). Every case drives a stub server: the
  shared one holds other runs' live databases.
  """
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Database

  defp server(held, connected) do
    test = self()

    fn sql, params ->
      send(test, {:sql, sql, params})

      case {sql, params} do
        {"SELECT pg_try_advisory_lock" <> _, [key]} ->
          [[key not in held]]

        {"SELECT 1 FROM pg_stat_activity" <> _, [name]} ->
          if name in connected, do: [[1]], else: []

        {"SELECT pg_advisory_unlock" <> _, [_key]} ->
          [[true]]

        {"DROP DATABASE" <> _, []} ->
          []
      end
    end
  end

  @names [
    "lagrange_test_2745242_45da2457_resher",
    "lagrange_test_2745242_45da2457_resher_2",
    "lagrange_test_111_aaaa_shop",
    "lagrange_test_222_bbbb_shop",
    "lagrange_test_333_cccc",
    "lagrange_test_444_dddd"
  ]

  @tag scenario: "testing/FR-9175/S1"
  @tag subject: ["LagrangeTestKit.Database.drop_dead_runs/3/live-run", "testing/FR-9175/S1"]
  test "a run another namespace's pid hides keeps its databases while it holds its lock or a connection" do
    sql = server(["lagrange_test_2745242_45da2457"], ["lagrange_test_111_aaaa_shop"])

    assert Database.drop_dead_runs(@names, fn _pid -> false end, sql) ==
             ["lagrange_test_222_bbbb_shop", "lagrange_test_333_cccc", "lagrange_test_444_dddd"]

    refute_received {:sql,
                     ~s(DROP DATABASE IF EXISTS "lagrange_test_2745242_45da2457_resher") <> _, _}

    refute_received {:sql, ~s(DROP DATABASE IF EXISTS "lagrange_test_111_aaaa_shop") <> _, _}
    assert_received {:sql, "SELECT pg_advisory_unlock" <> _, ["lagrange_test_111_aaaa"]}
    refute_received {:sql, "SELECT pg_advisory_unlock" <> _, ["lagrange_test_2745242_45da2457"]}
  end

  @tag scenario: "testing/FR-9175/S2"
  @tag subject: ["LagrangeTestKit.Database.drop_dead_runs/3/alive-pid", "testing/FR-9175/S2"]
  test "a run whose pid is alive here is not touched" do
    assert Database.drop_dead_runs(@names, fn _pid -> true end, server([], [])) == []
    refute_received {:sql, _, _}
  end

  @gb 1024 * 1024 * 1024

  defp templates_server(rows) do
    test = self()
    used = for row <- rows, into: %{}, do: {hd(row), List.last(row)}

    fn sql, params ->
      send(test, {:sql, sql, params})

      case sql do
        "SELECT datname, pg_database_size" <> _ ->
          rows

        "SELECT pg_try_advisory_lock" <> _ ->
          if hd(params) == "lagrange_tpl_busy", do: [[false]], else: [[true]]

        "SELECT shobj_description" <> _ ->
          [[used[hd(params)]]]

        _ ->
          []
      end
    end
  end

  # protects: a full tmpfs never stops a template build while stale templates exist
  @tag subject: "LagrangeTestKit.Database.make_room/2/oldest-first"
  test "drops the oldest unused templates until the new one fits, and keeps one in use" do
    sql =
      templates_server([
        ["lagrange_tpl_new", 1 * @gb, "300"],
        ["lagrange_tpl_busy", 1 * @gb, "100"],
        ["lagrange_tpl_old", 1 * @gb, "200"],
        ["lagrange_tpl_older", 1 * @gb, "50"],
        ["template1", 9 * @gb, nil]
      ])

    assert Database.evict([{"a", @gb, "20"}, {"b", @gb, "10"}, {"c", @gb, "30"}], 0) ==
             ["b", "a"]

    assert Database.evict([{"a", @gb, "20"}], 2 * @gb) == []
    assert Database.evict([{"a", @gb, "20"}], nil) == []

    assert Database.make_room(sql, 0) == :ok

    assert_received {:sql, ~s(DROP DATABASE IF EXISTS "lagrange_tpl_older") <> _, _}
    refute_received {:sql, ~s(DROP DATABASE IF EXISTS "lagrange_tpl_busy") <> _, _}
    refute_received {:sql, ~s(DROP DATABASE IF EXISTS "lagrange_tpl_new") <> _, _}
    refute_received {:sql, ~s(DROP DATABASE IF EXISTS "template1") <> _, _}

    assert Database.make_room(sql, 0, "lagrange_tpl_older") == :ok
    refute_received {:sql, ~s(DROP DATABASE IF EXISTS "lagrange_tpl_older") <> _, _}
  end

  defp dropped(acc \\ []) do
    receive do
      {:sql, "DROP DATABASE IF EXISTS " <> name, _} ->
        dropped([name |> String.split(~s(")) |> Enum.at(1) | acc])

      {:sql, _, _} ->
        dropped(acc)
    after
      0 -> Enum.sort(acc)
    end
  end

  # protects: the test server's memory holds the templates in use, not every one built in days
  @tag subject: "LagrangeTestKit.Database.drop_stale_templates/4/idle"
  test "drops templates idle for hours and a killed build's copy, and keeps the last used" do
    now = 1_000_000
    hours = &Integer.to_string(now - &1 * 3600)

    rows = [
      ["lagrange_tpl_fresh", true, hours.(1)],
      ["lagrange_tpl_second", true, hours.(4)],
      ["lagrange_tpl_third", true, hours.(5)],
      ["lagrange_tpl_idle", true, hours.(6)],
      ["lagrange_tpl_live", true, hours.(70)],
      ["lagrange_tpl_dead_building", false, nil],
      ["lagrange_tpl_busy_building", false, nil],
      ["lagrange_test_1_aa", false, nil],
      ["template1", true, nil]
    ]

    live = fn -> MapSet.new(["lagrange_tpl_live"]) end
    Database.drop_stale_templates(rows, live, now, templates_server(rows))

    assert dropped() == ["lagrange_tpl_dead_building", "lagrange_tpl_idle"]
  end

  # protects: a run that took a template after the reaper listed it still clones it
  @tag subject: "LagrangeTestKit.Database.drop_stale_templates/4/taken-since"
  test "keeps an idle template a run has used since it was listed" do
    listed = for n <- 1..4, do: ["lagrange_tpl_#{n}", true, "#{n}"]
    now_used = for [name, flag, _] <- listed, do: [name, flag, "999999"]

    Database.drop_stale_templates(listed, &MapSet.new/0, 1_000_000, templates_server(now_used))
    assert dropped() == []
  end
end
