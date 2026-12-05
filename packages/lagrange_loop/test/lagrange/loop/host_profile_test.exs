defmodule Lagrange.Loop.HostProfileRouteWaitTest do
  # protects: a host profile's `route_wait` bounds how long a refused gate
  # waits for a lighter seat; 0 runs it here at once, and a value that is not
  # a number of seconds refuses the profile (coding-loop/FR-1503).
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Loop.{Config, Gate, HostProfile}

  @gate """
  #!/bin/sh
  echo "$*" >> "$(dirname "$0")/gate.log"
  echo '{"name":"format","status":"passed","findings":[]}'
  exit 0
  """

  @refusing """
  #!/bin/sh
  echo "$*" >> "$(dirname "$0")/remote.log"
  echo "gatehouse.remote: check-178 refused the run (exit 75: all 8 lane-gate seats of product are busy)" >&2
  exit 75
  """

  defp script!(dir, name, body) do
    path = Path.join(dir, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, 0o755)
    path
  end

  defp profile!(dir, body) do
    path = Path.join([dir, "host", "loop_host.exs"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    path
  end

  # The hosts of coding-loop/FR-1503/S1: load 100 on 16 CPUs here, a seat
  # at load 18 on 32 under its ceiling of 48.
  defp busier_here!(dir) do
    loadavg = Path.join(dir, "loadavg")
    File.write!(loadavg, "100 100 100 1/1 1\n")

    report = Path.join(dir, "report.json")

    File.write!(
      report,
      JSON.encode!(%{
        "seat" => "check-178",
        "cpus" => 32,
        "load" => 18,
        "ceiling" => 48,
        "heavy_seats" => 1,
        "held" => [],
        "queued" => [],
        "durations" => %{}
      }) <> "\n"
    )

    seats = Path.join(dir, "heavy-seats.exs")

    File.write!(seats, """
    [product: ["check-178": [host: "gate@check", remote: "gate@check:/srv/git/product.git"]]]
    """)

    script!(dir, "bin/ssh", "#!/bin/sh\ncat \"#{report}\"\n")

    Gatehouse.Config.put_scoped(:env, %{
      "GATEHOUSE_HEAVY_SEATS" => seats,
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_LOADAVG" => loadavg,
      "GATEHOUSE_SEAT_CPUS" => "16",
      "GATEHOUSE_LOAD_PER_CPU" => "1.5",
      "XDG_STATE_HOME" => Path.join(dir, "state"),
      "PATH" => Path.join(dir, "bin") <> ":" <> System.get_env("PATH")
    })
  end

  defp read(dir, name) do
    case File.read(Path.join(dir, name)) do
      {:ok, text} -> text
      _ -> ""
    end
  end

  test "route_wait 0 runs a refused gate here at once", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    busier_here!(dir)
    path = profile!(dir, "[route_wait: 0]")

    assert {:ok, %HostProfile{route_wait: 0} = profile} =
             HostProfile.load(root, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})

    test = self()
    check = Gate.on_host(&Gate.check/4, profile)

    result =
      check.(root, "precommit", "main",
        command: [script!(dir, "gate.sh", @gate)],
        remote_command: [script!(dir, "remote.sh", @refusing)],
        route: true,
        route_sleep: fn ms -> send(test, {:slept, ms}) end,
        env: []
      )

    refute_received {:slept, _}
    assert read(dir, "remote.log") |> String.split("\n", trim: true) |> length() == 1
    assert read(dir, "gate.log") =~ "precommit --base main --json"
    assert %{passed: true} = result
    log = File.read!(result.log)
    assert log =~ "route: check-178 refused the run (exit 75); running here", log
    refute log =~ "waiting up to", log
  end

  test "a route_wait that is not a number of seconds refuses the profile", %{dir: dir} do
    for value <- [~s("15m"), "-1", "1.5"] do
      path = profile!(dir, "[route_wait: #{value}]")

      assert {:error, reason} =
               HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})

      assert reason =~ "`route_wait`", reason
      assert reason =~ "a number of seconds", reason
    end
  end

  @tag scenario: "coding-loop/FR-2038/S1"
  test "a key this loop does not know is ignored with one warning", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    path = profile!(dir, "[lanes: 2, future_knob: [every_minutes: 5]]")

    log =
      capture_log(fn ->
        assert {:ok, %HostProfile{lanes: 2, ignored: [:future_knob]} = profile} =
                 HostProfile.load(root, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})

        send(self(), {:profile, profile})
      end)

    assert_received {:profile, profile}
    assert [_] = Regex.scan(~r/`future_knob`/, log)
    assert log =~ path

    block = HostProfile.block(profile, Config.load(root))
    assert block["ignored"] == ["future_knob"]
    assert block["supplied"] == ["lanes"]
    assert block["budgets"]["lanes"]["value"] == 2
    assert block["budgets"]["lanes"]["source"] == "profile"
    assert Enum.any?(HostProfile.lines(profile, Config.load(root)), &(&1 =~ "`future_knob`"))
  end

  @tag scenario: "coding-loop/FR-2038/S2"
  test "a key of the loop: settings still refuses the profile", %{dir: dir} do
    path = profile!(dir, "[repairs: 5]")

    assert {:error, reason} =
             HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})

    assert reason =~ "`repairs`"
    assert reason =~ path
  end

  @tag scenario: "coding-loop/FR-2038/S3"
  test "a known key with a bad value still refuses the profile", %{dir: dir} do
    path = profile!(dir, ~s([lanes: "many"]))

    assert {:error, reason} =
             HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})

    assert reason =~ "`lanes`"
    assert reason =~ path
  end
end
