defmodule Gatehouse.HeavyRunDiskTest do
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture
  alias Gatehouse.HeavyRun.DockerDisk

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @fixtures Path.expand("../fixtures/docker_df", __DIR__)

  @gate """
  defmodule Gate do
    def steps(_gate) do
      [%Gatehouse.Step{name: "fake", run: fn _ -> File.write!("ran", "") end, fix: {:edit, "x"}}]
    end
  end
  """

  setup %{tmp_dir: dir} do
    # A scratch repository of its own, so git discovery never climbs out of the
    # fixture into the checkout the suite runs in (whose main may lag origin/main).
    GitFixture.repo!(dir, %{"README" => "fixture\n"})

    port = Gatehouse.Ports.heavy_port()

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil}
    ]

    {:ok, env: env, dir: dir}
  end

  # Each prune the reclaim runs is appended to `pruned`, answered by `freed`.
  defp prepush(context, probe, freed \\ "0B") do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:docker_free_bytes, #{probe})
    Gatehouse.Config.put_override(:docker_reclaim, fn args ->
      File.write!("pruned", Enum.join(args, " ") <> "\\n", [:append])
      "Deleted build cache objects:\\nTotal reclaimed space: #{freed}\\n"
    end)
    # The volume's room is the disk floor's (testing/FR-1057), not this test's:
    # the reading stands in, so a host's own free space never refuses the run.
    Gatehouse.Config.put_override(:disk_free_bytes, 1_000_000_000_000)
    Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
    #{@gate}
    Gatehouse.Gates.main(:prepush, gates: Gate)
    """

    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    System.cmd("elixir", code_path ++ ["-e", script],
      cd: context.dir,
      env: context.env,
      stderr_to_stdout: true
    )
  end

  defp ran?(context), do: File.exists?(Path.join(context.dir, "ran"))

  defp pruned(context) do
    case File.read(Path.join(context.dir, "pruned")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  @tag subject: "testing/FR-945/S1"
  test "testing/FR-945/S1 a full disk refuses before any step", context do
    {output, status} = prepush(context, "{:ok, 807_000_000}")

    assert status != 0
    assert output =~ "807 MB free, below the 3 GB floor"
    assert output =~ "docker system df"
    refute ran?(context)
  end

  @tag subject: "testing/FR-945/S2"
  test "testing/FR-945/S2 enough disk runs the steps", context do
    {output, 0} = prepush(context, "{:ok, 5_000_000_000}")

    refute output =~ "floor"
    assert ran?(context)
  end

  @tag subject: "testing/FR-945/S3"
  test "testing/FR-945/S3 no Docker skips the check and runs the steps", context do
    {output, 0} = prepush(context, ~s|{:error, "no docker executable"}|)

    assert output =~ "Docker disk check skipped: no docker executable"
    assert ran?(context)
  end

  @tag subject: "testing/FR-945/S4"
  test "testing/FR-945/S4 the floor comes from .gatehouse.exs", context do
    File.write!(
      Path.join(context.dir, ".gatehouse.exs"),
      "[heavy_run: [docker_free_floor: 10_000_000_000]]"
    )

    {output, status} = prepush(context, "{:ok, 5_000_000_000}")

    assert status != 0
    assert output =~ "5 GB free, below the 10 GB floor"
    refute ran?(context)

    File.write!(Path.join(context.dir, ".gatehouse.exs"), "[heavy_run: [docker_free_floor: 0]]")
    assert {_, 0} = prepush(context, "{:ok, 0}")
    assert ran?(context)
  end

  @prunes ["container prune -f", "builder prune -f", "image prune -f"]

  @tag scenario: "testing/FR-1377/S1"
  test "testing/FR-1377/S1 reclaiming lifts the disk above the floor", context do
    {output, 0} =
      prepush(context, "[{:ok, 1_900_000_000}, {:ok, 8_800_000_000}]", "6.9GB")

    assert output =~
             "heavy run: the Docker VM has 1.9 GB free, below the 3 GB floor; " <>
               "reclaimed containers 6.9GB, build cache 6.9GB, images 6.9GB"

    assert pruned(context) == @prunes
    refute output =~ "docker system df"
    assert ran?(context)
  end

  @tag scenario: "testing/FR-1377/S2"
  test "testing/FR-1377/S2 still below the floor after the reclaim", context do
    {output, status} = prepush(context, "[{:ok, 807_000_000}, {:ok, 807_000_000}]")

    assert status != 0
    assert output =~ "below the 3 GB floor; reclaimed containers 0B, build cache 0B, images 0B"

    assert output =~
             "the Docker VM has 807 MB free, below the 3 GB floor after reclaiming " <>
               "stopped containers, the build cache and dangling images."

    assert output =~ "`heavy_run: [docker_reclaim: false]` the reclaim"
    assert output =~ "docker system df"
    assert pruned(context) == @prunes
    refute ran?(context)
  end

  @tag scenario: "testing/FR-1377/S3"
  test "testing/FR-1377/S3 reclaiming turned off", context do
    File.write!(Path.join(context.dir, ".gatehouse.exs"), "[heavy_run: [docker_reclaim: false]]")

    {output, status} = prepush(context, "{:ok, 807_000_000}")

    assert status != 0
    assert output =~ "807 MB free, below the 3 GB floor, with the reclaim off"
    assert output =~ "docker system df"
    refute output =~ "reclaimed"
    assert pruned(context) == []
    refute ran?(context)
  end

  describe "df output captured from Docker Desktop" do
    for {file, available} <- [
          {"docker_desktop_busybox.txt", 6_455_376},
          {"docker_desktop_gnu.txt", 6_455_380}
        ] do
      test "#{file} reads the available column",
        do:
          assert(
            DockerDisk.parse(File.read!(Path.join(@fixtures, unquote(file)))) ==
              {:ok, unquote(available) * 1024}
          )
    end

    test "output without a row is unreadable" do
      assert {:error, "unreadable df output" <> _} = DockerDisk.parse("Filesystem 1024-blocks\n")
    end
  end
end
