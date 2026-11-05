defmodule Lagrange.Loop.HostProfileTest do
  # protects: a host profile sets only where and how much, never how: a
  # behaviour key refuses every command before a run starts, no profile
  # gives the defaults, and status names the profile and its values.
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
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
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

  test "a value of the wrong kind refuses, naming the key", %{dir: dir} do
    path = profile!(dir, "[service: :upstart]")

    assert {:error, reason} =
             HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})

    assert reason =~ "`service`"
    assert reason =~ path
  end
end
