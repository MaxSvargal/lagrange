defmodule LagrangeTestKit.StartConfigTest do
  @moduledoc """
  `LagrangeTestKit.start/0` reads its options from config and does the generic setup
  (`testing/FR-1620`). Each case runs a fixture app's suite in a child `mix test`
  (`KitTest.ChildSuite`), because the helper starts ExUnit and removes variables of its VM.
  """
  # protects: testing/FR-1620 - one `start()` removes the GIT_* variables, sizes max_cases from the pool and mocks the ports
  use ExUnit.Case, async: true

  alias KitTest.ChildSuite

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 240_000

  @git ~w(GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR GIT_PREFIX)

  @config """
  config :fixture, Fixture.Repo, pool_size: 7

  config :lagrange_test_kit,
    ports: [mailer: Fixture.Mailer]

  config :lagrange_test_kit, LagrangeTestKit,
    repos: [Fixture.Repo],
    exunit: [exclude: [:browser]]
  """

  @lib """
  defmodule Fixture.Repo do
    use Ecto.Repo, otp_app: :fixture, adapter: Ecto.Adapters.Postgres
  end

  defmodule Fixture.Mailer do
    @callback deliver(map()) :: :ok
  end
  """

  @probe """
  defmodule Fixture.ProbeTest do
    use ExUnit.Case

    test "the VM the helper started" do
      for name <- ~w(#{Enum.join(@git, " ")}) do
        IO.puts("probe \#{String.downcase(name)}=\#{inspect(System.get_env(name))}")
      end

      config = ExUnit.configuration()
      IO.puts("probe max_cases=\#{config[:max_cases]}")
      IO.puts("probe browser_excluded=\#{:browser in config[:exclude]}")

      mock = Module.concat([LagrangeTestKit.Ports.Mock, "Mailer", Fixture.Mailer])
      IO.puts("probe mock_loaded=\#{Code.ensure_loaded?(mock)}")
    end
  end
  """

  defp suite(dir, helper, config, opts \\ []) do
    ChildSuite.run(
      dir,
      %{
        "lib/fixture.ex" => @lib,
        "test/test_helper.exs" => helper,
        "test/probe_test.exs" => @probe
      },
      config,
      Keyword.put_new(opts, :env, Enum.map(@git, &{&1, "/nonexistent/git"}))
    )
  end

  @tag scenario: "testing/FR-1620/S1"
  test "a one-line helper removes the hook's variables, excludes, sizes max_cases and mocks the port",
       %{tmp_dir: dir} do
    {output, status} = suite(dir, "LagrangeTestKit.start()\n", @config)
    probes = ChildSuite.probes(output)

    assert status == 0, output
    for name <- @git, do: assert(probes[String.downcase(name)] == "nil", name)
    assert probes["browser_excluded"] == "true"
    assert probes["max_cases"] == "7"
    assert probes["mock_loaded"] == "true"
  end

  @tag scenario: "testing/FR-1620/S2"
  test "the command line wins over the pool size", %{tmp_dir: dir} do
    {output, status} =
      suite(dir, "LagrangeTestKit.start()\n", @config, args: ["--max-cases", "1"])

    assert status == 0, output
    assert ChildSuite.probes(output)["max_cases"] == "1"
  end

  @tag scenario: "testing/FR-1620/S3"
  test "no config leaves the ExUnit options of start/1 as they were", %{tmp_dir: dir} do
    config = "config :fixture, Fixture.Repo, pool_size: 7\n"

    {output, status} =
      suite(dir, "LagrangeTestKit.start(repos: [Fixture.Repo])\n", config)

    probes = ChildSuite.probes(output)

    assert status == 0, output
    assert probes["browser_excluded"] == "false"
    assert probes["mock_loaded"] == "false"
    assert output =~ "skipping"
  end

  @tag scenario: "testing/FR-1620/S1"
  test "the shares of test/shares.exs are started when the file exists", %{tmp_dir: dir} do
    shares = """
    defmodule Fixture.SharesTest do
      use ExUnit.Case
      @moduletag shares: [fixture_port: 1]

      test "the kit's shares server holds the file's capacity" do
        IO.puts("probe shares=\#{inspect(Process.whereis(LagrangeTestKit.Shares) != nil)}")
      end
    end
    """

    {output, status} =
      ChildSuite.run(
        dir,
        %{
          "lib/fixture.ex" => @lib,
          "test/shares.exs" => "[fixture_port: 1, mixed: :serial]\n",
          "test/test_helper.exs" => "LagrangeTestKit.start()\n",
          "test/shares_test.exs" => shares
        },
        @config
      )

    assert status == 0, output
    assert ChildSuite.probes(output)["shares"] == "true"
  end
end
