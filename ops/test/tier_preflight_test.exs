defmodule Ops.TierPreflightTest do
  @moduledoc """
  A tier's `preflight:` (`testing/FR-1074`): `LagrangeTestKit.Lanes.preflight/2`
  runs from the lane table's `prepare/2`, before any lane of the tier
  starts, in a lane runner of its own BEAM with a `docker` that records
  each call.
  """
  use ExUnit.Case, async: true
  # protects: a heavy tier's cheap checks fail it before any container starts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @root Path.expand("../..", __DIR__)

  # One script tier lane that calls `docker`; the table's prepare runs the
  # preflight of a fixture tier whose step is the first argument.
  @runner """
  Application.ensure_all_started(:mix)
  [step] = System.argv()

  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :single
    def at_once, do: 1

    def prepare(lanes, _dir) do
      step = System.get_env("PREFLIGHT_STEP")
      tier = [tag: :fixture_docker, preflight: %{"." => [{".", ["sh", "-c", step]}]}]
      LagrangeTestKit.Lanes.preflight(lanes, tiers: [tier], root: File.cwd!())
    end
  end

  System.put_env("PREFLIGHT_STEP", step)
  lanes = [{"tier-fixture_docker", ".", {:script, "./lane.sh"}, []}]
  Gatehouse.Tests.Lanes.run(lanes, nil, root: File.cwd!(), table: Table, compile: false)
  IO.puts("in")
  """

  defp run_tier(dir, step) do
    # The lane runner reads the recorded passes under the git directory of
    # its root, and `Gatehouse.Tests.TmpDir` fences `tmp/` off the checkout
    # for every other suite of this VM: the folder is a repository of its own.
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    File.write!(Path.join(dir, "docker"), "#!/bin/sh\necho docker-$1 >> calls\n")
    File.write!(Path.join(dir, "lane.sh"), "#!/bin/sh\necho lane >> calls\ndocker run fixture\n")
    for script <- ~w(docker lane.sh), do: File.chmod!(Path.join(dir, script), 0o755)

    {:ok, probe} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(probe)
    :gen_tcp.close(probe)

    env = [
      {"PATH", dir <> ":" <> System.get_env("PATH")},
      {"GATEHOUSE_HEAVY_PORT", to_string(port)},
      {"GATEHOUSE_MACHINE_SLOTS", "1"},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
      {"GATEHOUSE_MACHINE_SLOT", nil},
      {"GATEHOUSE_TEST_PASSES", nil},
      {"GATEHOUSE_KEEP_GOING", nil}
    ]

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    System.cmd("elixir", paths ++ ["-e", @runner, step],
      cd: dir,
      env: env,
      stderr_to_stdout: true
    )
  end

  defp calls(dir) do
    case File.read(Path.join(dir, "calls")) do
      {:ok, body} -> String.split(body)
      {:error, :enoent} -> []
    end
  end

  @tag timeout: 120_000
  @tag scenario: "testing/FR-1074/S1"
  test "a preflight failure starts no container", %{tmp_dir: dir} do
    {out, status} = run_tier(dir, "echo preflight >> calls; exit 3")

    assert status != 0
    assert out =~ "the preflight of tier fixture_docker failed"
    assert out =~ "echo preflight >> calls; exit 3"
    refute out =~ ~r/^in$/m
    assert calls(dir) == ["preflight"]
  end

  @tag timeout: 120_000
  @tag scenario: "testing/FR-1074/S2"
  test "a passing preflight lets the tier run", %{tmp_dir: dir} do
    {out, status} = run_tier(dir, "echo preflight >> calls")

    assert status == 0, out
    assert out =~ ~r/^in$/m
    assert ["preflight" | _] = calls(dir)
    assert Enum.filter(calls(dir), &(&1 in ~w(lane docker-run))) == ~w(lane docker-run)
  end

  @tag subject: "LagrangeTestKit.Lanes/preflight-names-files"
  test "each test glob a tier's preflight names matches a file" do
    for tier <- LagrangeTestKit.Tiers.all(),
        {_lane_dir, steps} <- tier[:preflight] || %{},
        {dir, {:tests, globs}} <- steps,
        glob <- globs do
      assert Path.wildcard(Path.join([@root, dir, glob])) != [],
             "tier #{tier[:tag]}: #{dir}/#{glob} matches no file"
    end

    assert LagrangeTestKit.Tiers.all()
           |> Enum.find(&(&1[:tag] == :integration_docker))
           |> Map.fetch!(:preflight)
  end
end
