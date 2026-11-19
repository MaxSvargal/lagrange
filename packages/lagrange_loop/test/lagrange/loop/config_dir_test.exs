defmodule Lagrange.Loop.ConfigDirTest do
  # protects: coding-loop/FR-471/S1 and S2 - the default account's turns, its limit hold and
  # the loop's skill lookup use `loop: [config_dir:]`, never the caller's `CLAUDE_CONFIG_DIR`;
  # with none named the turn unsets it (SCR-005).
  use Lagrange.Loop.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.{Accounts, Config, LimitHold}

  defp config_dir(request),
    do: Enum.find_value(request.env, fn {k, v} -> k == "CLAUDE_CONFIG_DIR" && v end)

  # A marketplace known only under `config_dir` that provides the code skill.
  defp market!(dir, config_dir) do
    market = Path.join(dir, "market")

    write!(market, ".claude-plugin/marketplace.json", ~s({"name": "m",
      "plugins": [{"name": "p", "source": "./p"}]}))

    write!(market, "p/.claude-plugin/plugin.json", ~s({"name": "p", "version": "0.1.0"}))

    write!(
      market,
      "p/skills/openspec-apply-change/SKILL.md",
      "---\nname: openspec-apply-change\n---\n"
    )

    write!(
      config_dir,
      "plugins/known_marketplaces.json",
      ~s({"m": {"installLocation": #{inspect(market)}}})
    )
  end

  @tag scenario: "coding-loop/FR-471/S1"
  test "a caller's config dir does not leak into the turn", %{dir: dir} do
    loop_dir = Path.join(dir, "srv-loop-claude")
    market!(dir, loop_dir)

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[config_dir: #{inspect(loop_dir)}]",
        files: %{".claude/settings.json" => ~s({"enabledPlugins": {"p@m": true}})}
      )

    with_env(%{"CLAUDE_CONFIG_DIR" => Path.join(dir, "person-claude-work")})

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert [_ | _] = requests = ScriptedAgent.requests(script)
    assert Enum.map(requests, &config_dir/1) |> Enum.uniq() == [loop_dir]

    config = Config.load(root)
    assert LimitHold.account(config) == loop_dir
    assert [%{name: "default", dir: ^loop_dir}] = Accounts.pool(nil, config)

    [started | _] = events(loop, "task_started")

    assert %{"name" => "openspec-apply-change", "source" => "p@0.1.0"} in Enum.map(
             started.data["skills"],
             &Map.take(&1, ["name", "source"])
           )
  end

  @tag scenario: "coding-loop/FR-471/S2"
  test "the default is the loop user's home", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    with_env(%{"CLAUDE_CONFIG_DIR" => Path.join(dir, "other")})
    home = Path.join(System.user_home!(), ".claude")

    {{:ok, :converged, _}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    # SCR-005: with no `config_dir:` the turn unsets the variable, so the CLI reads its own
    # default `~/.claude` and the caller's `other` never reaches it.
    assert [_ | _] = requests = ScriptedAgent.requests(script)

    assert Enum.map(requests, &List.keyfind(&1.env, "CLAUDE_CONFIG_DIR", 0)) |> Enum.uniq() ==
             [{"CLAUDE_CONFIG_DIR", false}]

    assert LimitHold.account(Config.load(root)) == home
  end

  test "config_dir: is a path or nil" do
    assert Config.validate(config_dir: "/srv/loop/.claude")[:config_dir] == "/srv/loop/.claude"
    assert Config.validate([])[:config_dir] == nil
    assert_raise ArgumentError, ~r/config_dir/, fn -> Config.validate(config_dir: 1) end
  end
end
