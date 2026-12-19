defmodule Lagrange.Loop.ProvidersTest do
  # protects: a provider is one credential granted to tenants; turns of a
  # tenant run only on the providers granted to it, one Unix account each;
  # a provider whose kind misses an item of the adapter contract is refused by
  # name, kind and item while the others serve; no `providers` key is today's
  # one `default` provider; and no output holds a credential's value
  # (coding-loop/FR-184).
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, HostProfile, Providers}
  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.Test.FakeKinds.NoMcp

  @host [version: &__MODULE__.version/1, sudo: &__MODULE__.sudo?/1]

  def version(_provider), do: "2.1.300"
  def sudo?(_account), do: true

  defp profile!(dir, terms) do
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, inspect([root: Path.join(dir, "host_root")] ++ terms))
    {:ok, profile} = HostProfile.load(Path.join(dir, "shop"), %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  defp request(dir),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: dir,
      model: [model: "opus"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  defp claude(name, grant, extra \\ []),
    do: [name: name, kind: :claude_cli, account: name, lanes: 1, grant: grant] ++ extra

  @tag scenario: "coding-loop/FR-184/S1"
  test "two accounts granted to one tenant run two coder turns at once, one each", %{dir: dir} do
    profile =
      profile!(dir,
        tenant: "shop",
        lanes: 2,
        providers: [claude("s1-claude-a", ["shop"]), claude("s1-claude-b", ["shop"])]
      )

    checked = Providers.configure(profile.providers, [tenant: "shop"] ++ @host)
    assert Providers.refusals(checked) == []

    pool = Accounts.pool(profile)

    assert Enum.map(pool, &{&1.provider, &1.user}) == [
             {"s1-claude-a", "s1-claude-a"},
             {"s1-claude-b", "s1-claude-b"}
           ]

    test = self()

    turns =
      for _ <- 1..2 do
        Task.async(fn ->
          Accounts.turn(
            request(dir),
            fn req ->
              send(test, {:started, req.as})
              receive do: (:go -> {:ok, %{session_id: req.as, events: []}})
            end,
            pool: pool,
            machine: nil,
            waiting: fn -> :ok end,
            limit_wait: 60,
            notify: fn _ -> :ok end
          )
        end)
      end

    as =
      for _ <- 1..2 do
        assert_receive {:started, as}, 5_000
        as
      end

    # Both turns run at once: each started before either was let go.
    assert Enum.sort(as) == ["s1-claude-a", "s1-claude-b"]
    Enum.each(turns, &send(&1.pid, :go))

    providers =
      for t <- turns do
        {:ok, turn} = Task.await(t)
        turn.provider
      end

    assert Enum.sort(providers) == ["s1-claude-a", "s1-claude-b"]
  end

  @tag scenario: "coding-loop/FR-184/S2"
  test "a provider granted only to another tenant shows not granted and serves no turn",
       %{dir: dir} do
    profile =
      profile!(dir,
        tenant: "shop",
        providers: [
          claude("s2-claude-a", ["shop"]),
          [name: "codex-x", kind: :codex_cli, account: "codex-x", grant: ["blog"]]
        ]
      )

    checked = Providers.configure(profile.providers, [tenant: "shop"] ++ @host)
    rows = Map.new(checked, fn {p, s} -> {p.name, Providers.row(p, s)["state"]} end)

    assert rows["codex-x"] == "not granted"
    assert rows["s2-claude-a"] == "free"
    assert Enum.map(Accounts.pool(profile), & &1.provider) == ["s2-claude-a"]
  end

  @tag scenario: "coding-loop/FR-184/S3"
  test "a kind that keeps no MCP server out is refused by name and item; the others serve",
       %{dir: dir} do
    profile =
      profile!(dir,
        tenant: "shop",
        providers: [
          [name: "cur-a", kind: :cursor_cli, account: "cur-a", grant: ["shop"]],
          claude("s3-claude-a", ["shop"])
        ]
      )

    opts = [tenant: "shop", adapters: %{claude_cli: Cli, cursor_cli: NoMcp}] ++ @host
    checked = Providers.configure(profile.providers, opts)
    states = Map.new(checked, fn {p, s} -> {p.name, Providers.shown(s)} end)

    assert Providers.refusals(checked) == []
    assert states["cur-a"] =~ "cursor_cli"
    assert states["cur-a"] =~ "mcp"
    assert states["s3-claude-a"] == "free"
    assert Enum.map(Accounts.pool(profile), & &1.provider) == ["s3-claude-a"]

    alone = Providers.check(Enum.filter(profile.providers, &(&1.name == "cur-a")), opts)
    assert [reason] = Providers.refusals(alone)
    assert reason =~ "cur-a"
    assert reason =~ "mcp"
  end

  test "a kind with no adapter, an uncovered CLI version and a missing sudo rule each refuse" do
    {:ok, [codex, claude]} =
      Providers.parse([
        [name: "codex-a", kind: :codex_cli, grant: ["shop"]],
        claude("claude-v", ["shop"])
      ])

    [{_, codex_state}] = Providers.check([codex], [tenant: "shop"] ++ @host)
    assert Providers.shown(codex_state) =~ "codex_cli has no adapter"

    [{_, old}] = Providers.check([claude], tenant: "shop", version: fn _ -> "1.0.9" end)
    assert Providers.shown(old) =~ "no recorded fixture for CLI version 1.0.9"

    [{_, no_sudo}] =
      Providers.check([claude], tenant: "shop", version: &version/1, sudo: fn _ -> false end)

    assert Providers.shown(no_sudo) =~ "may not run turns as claude-v"
  end

  @tag scenario: "coding-loop/FR-184/S4"
  test "with no providers key the loop serves from one default claude_cli provider",
       %{dir: dir} do
    profile = profile!(dir, lanes: 1)

    assert [p] = Providers.all(profile)
    assert {p.name, p.kind, p.lanes, p.account} == {"default", :claude_cli, 1, nil}
    assert [{^p, :ok}] = Providers.check([p], tenant: Providers.tenant(profile), host: true)
    assert Providers.row(p, :ok)["account"] == "the loop's account"
    assert [%{name: "default", user: nil}] = Accounts.pool(profile)
  end

  @tag scenario: "coding-loop/FR-184/S5"
  test "an api provider's key is named and shown set, never its value", %{dir: dir} do
    secret = "sk-live-0123456789abcdef"

    profile =
      profile!(dir,
        tenant: "shop",
        providers: [[name: "api-1", kind: :api, key_env: "KEY_ONE", grant: ["shop"]]]
      )

    env = %{"KEY_ONE" => secret}
    [{p, state}] = Providers.check(profile.providers, [tenant: "shop"] ++ @host)
    row = Providers.row(p, state, env)

    assert row["key_env"] == %{"name" => "KEY_ONE", "set" => true}
    block = HostProfile.block(profile, [])
    shown = inspect({row, block, HostProfile.lines(profile, [])})
    assert shown =~ "KEY_ONE"
    refute shown =~ secret
    refute shown =~ String.slice(secret, 0, 8)
  end

  test "a providers entry that does not read refuses the profile", %{dir: dir} do
    path = Path.join(dir, "bad_host.exs")
    File.write!(path, inspect(providers: [[name: "x", kind: :gemini_cli, grant: ["shop"]]]))

    assert {:error, reason} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    assert reason =~ "`providers` entry `x`"
  end
end
