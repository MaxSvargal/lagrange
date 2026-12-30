defmodule Lagrange.Loop.HostProfileTest do
  # protects: a host profile sets only where and how much, never how: a
  # behaviour key refuses every command before a run starts, no profile
  # gives the defaults, status names the profile and its values, and a
  # profile's lanes bound the turns of every loop on the machine.
  use Lagrange.Loop.Case, async: false

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.HostProfile
  alias Lagrange.Loop.Store.Loop

  defp profile!(dir, body) do
    path = Path.join([dir, "host", "loop_host.exs"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    path
  end

  defp mix_loop(root, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  defp status_json(root) do
    mix_loop(root, ["status", "--json"])
    assert_received {:mix_shell, :info, [json]}
    JSON.decode!(json)
  end

  @tag scenario: "coding-loop/FR-140/S1"
  test "a profile holding a behaviour key refuses the watch, naming the key and the file", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    path = profile!(dir, "[name: \"staging\", repairs: 5]")
    with_env(%{"LAGRANGE_LOOP_HOST" => path})

    error = assert_raise Mix.Error, fn -> mix_loop(root, ["watch"]) end
    assert error.message =~ "`repairs`"
    assert error.message =~ path
    assert Ash.read!(Loop) == []

    assert_raise Mix.Error, ~r/`repairs`/, fn -> mix_loop(root, ["run", "c"]) end
    assert Ash.read!(Loop) == []
  end

  @tag scenario: "coding-loop/FR-140/S2"
  test "with no profile, status names no file and every default", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    config = Path.join(dir, "xdg")
    with_env(%{"LAGRANGE_LOOP_HOST" => nil, "XDG_CONFIG_HOME" => config})

    %{"profile" => profile} = status_json(root)

    assert profile["file"] == nil
    assert profile["path"] == Path.join([config, "lagrange", "loop_host.exs"])
    assert profile["root"] == Path.join(Path.dirname(root), "_loop")
    assert profile["service"] == "none"
    assert profile["supplied"] == []

    for key <- ~w(lanes plan weekly_tokens reserve) do
      budget = profile["budgets"][key]
      assert budget["source"] == "loop", key
      assert budget["value"] == budget["loop"], key
    end
  end

  @tag scenario: ["coding-loop/FR-140/S3", "coding-loop/FR-012/S1"]
  test "a profile's lanes replace the loop: lanes on that host, in status and in the turns", %{
    dir: dir
  } do
    machine = Path.join(dir, "machine")
    path = profile!(dir, "[lanes: 1, root: #{inspect(machine)}]")
    with_env(%{"LAGRANGE_LOOP_HOST" => path})

    change = %{"c" => %{tasks: tasks(["1.1 One"])}}
    a = repo!(Path.join(dir, "a"), change, config: "[lanes: 3]")
    b = repo!(Path.join(dir, "b"), change, config: "[lanes: 3]")

    assert status_json(a)["profile"]["budgets"]["lanes"] ==
             %{"value" => 1, "source" => "profile", "loop" => 3}

    mix_loop(a, ["status"])
    assert_received {:mix_shell, :info, [text]}
    assert text =~ "Host profile: #{path}"
    assert text =~ "lanes: 1 (profile; loop: 3)"

    test = self()

    held = fn name ->
      %{
        write: %{"lib/#{name}.ex" => "defmodule #{String.upcase(name)} do\nend\n"},
        run: fn _request ->
          send(test, {:turn, name, self()})

          receive do
            :go -> :ok
          end
        end
      }
    end

    first = Task.async(fn -> run_loop(a, ["c"], [held.("a")]) end)
    assert_receive {:turn, "a", turn_a}, 30_000

    slot_wait = fn ms ->
      send(test, :b_waits)
      Process.sleep(ms)
    end

    second =
      Task.async(fn -> run_loop(b, ["c"], [held.("b")], waits: [sleep: slot_wait]) end)

    assert_receive :b_waits, 30_000
    refute_receive {:turn, "b", _}, 1_000

    mix_loop(b, ["status"])
    assert_received {:mix_shell, :info, [text]}
    assert text =~ ~r/loop \w+ c: running, its turn waits on lanes: 1 \(profile\)/

    send(turn_a, :go)
    assert_receive {:turn, "b", turn_b}, 30_000
    send(turn_b, :go)

    assert {{:ok, :converged, loop_a}, _} = Task.await(first, 60_000)
    assert {{:ok, :converged, loop_b}, _} = Task.await(second, 60_000)

    mix_loop(b, ["status"])
    assert_received {:mix_shell, :info, [text]}
    refute text =~ "turn waits on"

    assert events(loop_a, "turn_waiting") == []

    assert [%{data: %{"lanes" => 1, "source" => "profile"}}] =
             events(loop_b, "turn_waiting")
  end

  test "a value of the wrong kind refuses, naming the key", %{dir: dir} do
    path = profile!(dir, "[service: :upstart]")

    assert {:error, reason} =
             HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})

    assert reason =~ "`service`"
    assert reason =~ path
  end

  defp child_docker_host do
    {out, 0} = System.cmd("sh", ["-c", "printf %s \"${DOCKER_HOST-unset}\""])
    out
  end

  @tag scenario: "coding-loop/FR-140/S4"
  test "a profile's docker_host is the DOCKER_HOST of a process the loop starts",
       %{dir: dir} do
    socket = "unix:///run/user/424242/docker.sock"
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    path = profile!(dir, "[docker_host: #{inspect(socket)}]")
    with_env(%{"LAGRANGE_LOOP_HOST" => path})
    before = System.get_env("DOCKER_HOST")

    on_exit(fn -> HostProfile.restore(before) end)

    test = self()

    check = fn dir, gate, base, _opts ->
      send(test, {:docker_host, child_docker_host()})
      check(dir) |> tap(fn c -> send(test, {:check, gate, base, c.tree}) end)
    end

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "defmodule A do\nend\n"}}], check: check)

    assert_received {:docker_host, ^socket}
  end

  test "a profile without a docker_host leaves DOCKER_HOST as it was", %{dir: dir} do
    path = profile!(dir, "[name: \"staging\"]")
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})
    before = System.get_env("DOCKER_HOST")

    assert :ok = HostProfile.export(profile)
    assert System.get_env("DOCKER_HOST") == before
  end

  test "a steward entry holds the timer's minutes and the checkouts' directory", %{dir: dir} do
    env = fn path -> %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir} end

    for steward <- [
          [every_minutes: 5],
          [checkouts: "/srv/steward"],
          [every_minutes: 5, checkouts: "/srv/steward"]
        ] do
      path = profile!(dir, inspect(steward: steward))
      assert {:ok, %HostProfile{steward: ^steward}} = HostProfile.load(dir, env.(path))
    end

    for steward <- [
          [],
          [every_minutes: 0],
          [checkouts: ""],
          [checkouts: "steward"],
          [home: "/x"],
          5
        ] do
      path = profile!(dir, inspect(steward: steward))
      assert {:error, reason} = HostProfile.load(dir, env.(path))
      assert reason =~ "`steward`" and reason =~ "checkouts: DIR"
    end
  end

  test "docker_host is a non-empty string", %{dir: dir} do
    path = profile!(dir, "[docker_host: nil]")

    assert {:error, reason} =
             HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})

    assert reason =~ "`docker_host`"
  end

  @tag scenario: "coding-loop/FR-140/S5"
  test "a malformed account refuses the watch, naming accounts, the entry and the file", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    path = profile!(dir, ~S|[accounts: [[name: "one", dir: "relative/dir"]]]|)
    with_env(%{"LAGRANGE_LOOP_HOST" => path})

    error = assert_raise Mix.Error, fn -> mix_loop(root, ["watch"]) end
    assert error.message =~ "`accounts`"
    assert error.message =~ "`one`"
    assert error.message =~ path
    assert Ash.read!(Loop) == []
  end

  @tag scenario: "coding-loop/FR-140/S5"
  test "two accounts on one dir refuse, and a well-formed pool reaches status", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    same =
      profile!(dir, ~S|[accounts: [[name: "one", dir: "/a"], [name: "two", dir: "/a"]]]|)

    assert {:error, reason} = HostProfile.load(root, %{"LAGRANGE_LOOP_HOST" => same})
    assert reason =~ "`two`"

    path =
      profile!(
        dir,
        ~S|[accounts: [[name: "one", dir: "/a"], [name: "two", dir: "/b"]]]|
      )

    with_env(%{"LAGRANGE_LOOP_HOST" => path})
    assert %{"profile" => %{"accounts" => ["one", "two"]}} = status_json(root)
  end

  @tag scenario: "coding-loop/FR-140/S5"
  test "two accounts with no dir refuse naming the second, and one with no dir loads", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    two = profile!(dir, ~S|[accounts: [[name: "own"], [name: "other"]]]|)

    assert {:error, reason} = HostProfile.load(root, %{"LAGRANGE_LOOP_HOST" => two})
    assert reason =~ "`accounts`"
    assert reason =~ "`other`"

    one = profile!(dir, ~S|[accounts: [[name: "own"], [name: "two", dir: "/b"]]]|)
    assert {:ok, profile} = HostProfile.load(root, %{"LAGRANGE_LOOP_HOST" => one})
    assert [%{name: "own", dir: nil}, %{name: "two", dir: "/b"}] = profile.accounts
  end

  @tag scenario: "coding-loop/FR-140/S6"
  test "an account naming another user loads with that user, and one with a user and a dir refuses",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    pool = profile!(dir, ~S|[accounts: [[name: "own"], [name: "dev2", user: "dev2"]]]|)
    assert {:ok, profile} = HostProfile.load(root, %{"LAGRANGE_LOOP_HOST" => pool})

    assert [%{name: "own", dir: nil, user: nil}, %{name: "dev2", dir: nil, user: "dev2"}] =
             profile.accounts

    both = profile!(dir, ~S|[accounts: [[name: "dev2", user: "dev2", dir: "/srv/claude/dev2"]]]|)
    with_env(%{"LAGRANGE_LOOP_HOST" => both})

    error = assert_raise Mix.Error, fn -> mix_loop(root, ["watch"]) end
    assert error.message =~ "`accounts`"
    assert error.message =~ "`dev2`"
    assert Ash.read!(Loop) == []
  end
end
