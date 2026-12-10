defmodule Gatehouse.Tests.RetiredHelpersTest do
  @moduledoc "A product's retired test helpers only fall (`testing/FR-1838`)."
  # protects: Gatehouse.Tests.RetiredHelpers and the :retired check of Gatehouse.Tests.SuiteChecks
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Tests.{RetiredHelpers, SuiteChecks}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config """
  [
    tests: [
      retired_helpers: [
        {"with_app_env:navigation_areas", {:call, :with_app_env, first: :navigation_areas},
         "LagrangeTestKit.Env"},
        {"tenant_isolation_test", {:call, :tenant_isolation_test}, "the kit's tenant cases"},
        {"sign_in", {:call, :sign_in}, "LagrangeTestKit.Conn.sign_in/2"}
      ]
    ]
  ]
  """

  defp tenant_test(name),
    do: """
    defmodule #{name} do
      use ExUnit.Case
      tenant_isolation_test "orders", Shop.Order do
        :ok
      end
    end
    """

  # A repository on `main` holding `files` with the config above, checked out on a lane.
  defp lane!(dir, files) do
    repo!(dir, Map.put(files, ".gatehouse.exs", @config))
    git!(dir, ["checkout", "-q", "-b", "lane"])
    dir
  end

  defp retired(dir), do: SuiteChecks.findings(dir, :retired, base: "main")

  defp describe(findings),
    do: for(f <- findings, do: {f.file, f.line, f.detail, Map.get(f, :report, false)})

  test ":retired is one of the suite checks" do
    assert :retired in SuiteChecks.checks()
  end

  @tag scenario: "testing/FR-1838/S1"
  test "a new file that calls a retired helper is named with its line and replacement", %{
    tmp_dir: dir
  } do
    lane!(dir, %{
      "retired_helpers.ceiling" => "with_app_env:navigation_areas 1\n",
      "test/a_test.exs" => "with_app_env(context, :navigation_areas, [])\n"
    })

    put!(dir, "test/b_test.exs", """
    defmodule BTest do
      test "areas", context do
        with_app_env(context, :other_key, [])
        with_app_env(context, :navigation_areas, [])
      end
    end
    """)

    assert describe(retired(dir)) == [
             {"test/b_test.exs", 4,
              "calls with_app_env:navigation_areas; use LagrangeTestKit.Env", false},
             {"retired_helpers.ceiling", nil,
              "with_app_env:navigation_areas: 2 calls > row 1 in retired_helpers.ceiling; use LagrangeTestKit.Env",
              false}
           ]
  end

  @tag scenario: "testing/FR-1838/S2"
  test "a call moved from one file to another is still caught in the file that gained it", %{
    tmp_dir: dir
  } do
    lane!(dir, %{
      "retired_helpers.ceiling" => "tenant_isolation_test 2\n",
      "test/a_test.exs" => tenant_test("ATest"),
      "test/c_test.exs" => tenant_test("CTest")
    })

    put!(dir, "test/a_test.exs", "defmodule ATest do\nend\n")
    put!(dir, "test/b_test.exs", tenant_test("BTest"))

    assert describe(retired(dir)) == [
             {"test/b_test.exs", 3, "calls tenant_isolation_test; use the kit's tenant cases",
              false}
           ]
  end

  @tag scenario: "testing/FR-1838/S3"
  test "a row that waits is not checked", %{tmp_dir: dir} do
    lane!(dir, %{"retired_helpers.ceiling" => "# waits: 207 task 4.2 ConnCase.sign_in 244\n"})

    put!(
      dir,
      "test/conn_test.exs",
      "test \"page\", %{conn: conn} do\n  sign_in(conn, user)\nend\n"
    )

    assert retired(dir) == []
  end

  @tag scenario: "testing/FR-1838/S4"
  test "a raised row needs a change; a row above the count is reported with the value to write",
       %{tmp_dir: dir} do
    lane!(dir, %{"retired_helpers.ceiling" => "tenant_isolation_test 24\n"})

    put!(dir, "retired_helpers.ceiling", "tenant_isolation_test 25\n")

    assert describe(retired(dir)) == [
             {"retired_helpers.ceiling", nil,
              "tenant_isolation_test: row raised from 24 to 25 without # change:", false},
             {"retired_helpers.ceiling", nil, "tenant_isolation_test: lower the row to 0", true}
           ]

    put!(dir, "retired_helpers.ceiling", "tenant_isolation_test 25 # change: 219\n")

    assert describe(retired(dir)) == [
             {"retired_helpers.ceiling", nil, "tenant_isolation_test: lower the row to 0", true}
           ]
  end

  test "with no retired_helpers entries the check finds nothing", %{
    tmp_dir: dir
  } do
    put!(dir, "test/a_test.exs", "sign_in(conn, user)\n")
    assert SuiteChecks.findings(dir, :retired) == []
  end

  test "as a gate check, a reported finding is advisory and the rest block", %{tmp_dir: dir} do
    lane!(dir, %{"retired_helpers.ceiling" => "tenant_isolation_test 24\n"})
    put!(dir, "retired_helpers.ceiling", "tenant_isolation_test 25\n")

    Gatehouse.Base.with_ref("main", fn ->
      assert [raised, lower] = RetiredHelpers.findings(dir)
      assert %Gatehouse.Finding{rule: "retired_helpers", advisory: false} = raised

      assert %Gatehouse.Finding{advisory: true, message: "tenant_isolation_test: lower" <> _} =
               lower
    end)
  end

  @source """
  defmodule ShopTest do
    use Shop.TenantCase
    import Shop.ConnCase

    @doc \"\"\"
    sign_in(conn, user) in a heredoc does not count
    \"\"\"
    # sign_in(conn, user) in a comment does not count
    test "page", %{conn: conn} do
      conn |> sign_in(user)
      ShopWeb.ConnCase.sign_in(conn, user)
      Other.sign_in(conn, user)
      with_app_env(conn, :areas, [])
    end

    defp refused(result), do: result
    defp sign_in(conn, _user), do: conn
  end
  """

  for {matcher, lines} <- [
        {{:call, :sign_in}, [10, 11, 12]},
        {{:call, ShopWeb.ConnCase, :sign_in}, [10, 11]},
        {{:call, :with_app_env, first: :areas}, [13]},
        {{:call, :with_app_env, first: :other}, []},
        {{:defp, :refused}, [16]},
        {{:use, Shop.TenantCase}, [2]},
        {{:use, Shop.ConnCase}, []},
        {~r/^\s*import Shop\.ConnCase/, [3]}
      ] do
    test "#{inspect(matcher)} matches lines #{inspect(lines)}" do
      assert RetiredHelpers.lines(@source, unquote(Macro.escape(matcher))) == unquote(lines)
    end
  end

  test "a file that does not parse falls back to the helper's name" do
    assert RetiredHelpers.lines("sign_in(conn,\n(( sign_in", {:call, :sign_in}) == [1, 2]
  end
end
