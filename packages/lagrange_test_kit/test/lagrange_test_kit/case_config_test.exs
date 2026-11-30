defmodule LagrangeTestKit.CaseConfigTest do
  # protects: testing/FR-1619 - the kit cases read their options from config, and `use` options win
  use ExUnit.Case, async: false

  @data LagrangeTestKit.DataCase
  @conn LagrangeTestKit.ConnCase

  setup do
    on_exit(fn ->
      Application.delete_env(:lagrange_test_kit, @data)
      Application.delete_env(:lagrange_test_kit, @conn)
    end)
  end

  defp config(key, value), do: Application.put_env(:lagrange_test_kit, key, value)

  # A test module compiled at run time, so each test sets the config it compiles under.
  defp compile(case, opts, body \\ "") do
    module = Module.concat(__MODULE__, "M#{System.unique_integer([:positive])}")

    [{^module, _}] =
      Code.compile_string("""
      defmodule #{inspect(module)} do
        use #{inspect(case)}#{opts}
        #{body}
      end
      """)

    on_exit(fn ->
      :code.purge(module)
      :code.delete(module)
    end)

    module
  end

  defp other_connection do
    {:ok, conn} =
      Postgrex.start_link(Keyword.put(KitTest.Repo.config(), :pool, DBConnection.ConnectionPool))

    conn
  end

  @tag scenario: "testing/FR-1619/S1"
  test "a test module on the kit case with config only takes its repo, its tables and its imports" do
    config(@data, repo: KitTest.Repo, keep_tables: ["kit_subscribers"], import: [Ecto.Query])

    module =
      compile(@data, ", register: false", """
      def subscribers, do: from(s in KitTest.Subscriber)
      """)

    assert module.__data_case__()[:repo] == KitTest.Repo
    assert module.__data_case__()[:keep_tables] == ["kit_subscribers"]
    assert %Ecto.Query{} = module.subscribers()

    module.setup_sandbox(%{async: true})
    KitTest.Repo.insert!(%KitTest.Subscriber{email: "config@example.test"})
    assert KitTest.Repo.aggregate(module.subscribers(), :count) == 1

    # The row lives in the test's transaction: another connection never sees it.
    assert %{rows: [[0]]} =
             Postgrex.query!(other_connection(), "SELECT count(*) FROM kit_subscribers", [])
  end

  @tag scenario: "testing/FR-1619/S2"
  test "a use option wins over the same config key, and the other module is unchanged" do
    config(@data, repo: KitTest.Repo, keep_tables: ["kit_subscribers"])

    own = compile(@data, ", repo: nil, register: false")
    configured = compile(@data, ", register: false")

    assert own.__data_case__()[:repo] == nil
    assert own.__data_case__()[:keep_tables] == ["kit_subscribers"]
    assert configured.__data_case__()[:repo] == KitTest.Repo
  end

  @tag scenario: "testing/FR-1619/S3"
  test "an unknown key fails the compile naming it and the known keys" do
    config(@conn, repos: [KitTest.Repo])

    error = assert_raise CompileError, fn -> compile(@conn, ", register: false") end

    assert error.description =~ "repos:"
    assert error.description =~ "endpoint:"
    assert error.description =~ "keep_tables:"
  end

  @tag scenario: "testing/FR-1619/S3"
  test "an unknown key of the data case fails the data case compile" do
    config(@data, endpoint: KitTest.Endpoint)

    error = assert_raise CompileError, fn -> compile(@data, ", register: false") end

    assert error.description =~ "endpoint:"
    assert error.description =~ "repo:"
  end

  @tag scenario: "testing/FR-1619/S1"
  test "the conn case reads the data case keys and its own, and imports the kit's conn surface" do
    config(@data, keep_tables: ["kit_subscribers"], import: [Ecto.Query])
    config(@conn, endpoint: KitTest.Endpoint)

    module =
      compile(@conn, ", register: false", """
      def ping(conn), do: get(conn, "/ping")
      def query, do: from(s in KitTest.Subscriber)
      """)

    assert module.__data_case__()[:endpoint] == KitTest.Endpoint
    assert module.__data_case__()[:keep_tables] == ["kit_subscribers"]
    assert %Ecto.Query{} = module.query()
  end

  @tag scenario: "testing/FR-1619/S1"
  test "`use:` takes a module or a `{module, argument}` pair and the module runs async by default" do
    Code.compile_string("""
    defmodule LagrangeTestKit.CaseConfigTest.Probe do
      defmacro __using__(arg) do
        quote do
          def probed, do: unquote(arg)
        end
      end
    end
    """)

    config(@data, use: [{LagrangeTestKit.CaseConfigTest.Probe, :verified}])

    module = compile(@data, "")

    assert module.probed() == :verified
    assert %{async?: true} = module.__ex_unit__(:config)
  end
end
