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
  @tag subject: "LagrangeTestKit.Database.drop_dead_runs/3/live-run"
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
  @tag subject: "LagrangeTestKit.Database.drop_dead_runs/3/alive-pid"
  test "a run whose pid is alive here is not touched" do
    assert Database.drop_dead_runs(@names, fn _pid -> true end, server([], [])) == []
    refute_received {:sql, _, _}
  end

  @gb 1024 * 1024 * 1024

  defp templates_server(rows) do
    test = self()

    fn sql, params ->
      send(test, {:sql, sql, params})

      case sql do
        "SELECT datname, pg_database_size" <> _ ->
          rows

        "SELECT pg_try_advisory_lock" <> _ ->
          if hd(params) == "lagrange_tpl_busy", do: [[false]], else: [[true]]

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
end
