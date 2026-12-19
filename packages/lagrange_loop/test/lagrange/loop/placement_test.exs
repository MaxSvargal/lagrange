defmodule Lagrange.Loop.PlacementTest do
  # protects: role placement (coding-loop/FR-188): a role pinned to kinds runs
  # on them; `reviewer_apart` keeps the reviewer off the coder's provider or
  # kind and waits naming the setting when none is apart; by default the
  # reviewer may run on the coder's provider; and a placement naming an
  # undeclared provider refuses the start naming it.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, HostProfile, Pick, Preflight, Providers}

  @host [version: &__MODULE__.version/1, sudo: &__MODULE__.sudo?/1]

  def version(_provider), do: "2.1.300"
  def sudo?(_account), do: true

  defp row(name, kind \\ :claude_cli),
    do: %{name: name, kind: kind, busy: 0, lanes: 1, share: nil}

  defp pool!(dir, names) do
    path = Path.join(dir, "loop_host.exs")

    providers =
      for n <- names, do: [name: n, kind: :claude_cli, account: n, lanes: 1, grant: ["shop"]]

    File.write!(
      path,
      inspect(root: Path.join(dir, "host_root"), tenant: "shop", providers: providers)
    )

    {:ok, profile} = HostProfile.load(Path.join(dir, "shop"), %{"LAGRANGE_LOOP_HOST" => path})
    Providers.configure(profile.providers, [tenant: "shop"] ++ @host)
    Accounts.pool(profile)
  end

  defp review_turn(dir, pool, opts) do
    request = %{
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

    {:ok, turn} =
      Accounts.turn(
        request,
        fn req -> {:ok, %{session_id: req.as, events: []}} end,
        [
          pool: pool,
          machine: nil,
          waiting: fn -> :ok end,
          limit_wait: 60,
          notify: fn _ -> :ok end,
          kind: "reviewer"
        ] ++ opts
      )

    turn.provider
  end

  @tag scenario: "coding-loop/FR-188/S1"
  test "a planner pinned to claude_cli runs on the claude_cli provider" do
    rows = [row("codex-a", :codex_cli), row("claude-a")]
    placement = [planner: [kinds: [:claude_cli]]]

    assert Pick.pick(rows, :planner, placement: placement) == {:ok, "claude-a"}
    assert Pick.pick(rows, :coder, placement: placement) == {:ok, "claude-a"}
    assert Pick.ranked(rows, :coder, placement: placement) == ["claude-a", "codex-a"]
  end

  @tag scenario: "coding-loop/FR-188/S2"
  test "reviewer_apart :provider runs the reviewer on another provider", %{dir: dir} do
    pool = pool!(dir, ["p2-claude-a", "p2-claude-b"])
    coder = %{name: "p2-claude-a", kind: :claude_cli}

    assert review_turn(dir, pool, reviewer_apart: :provider, coder: coder) == "p2-claude-b"
  end

  @tag scenario: "coding-loop/FR-188/S3"
  test "reviewer_apart :kind with only claude_cli providers waits naming the setting" do
    rows = [row("claude-a"), row("claude-b")]

    assert {:wait, reasons} =
             Pick.pick(rows, :reviewer,
               reviewer_apart: :kind,
               coder: %{name: "claude-a", kind: :claude_cli}
             )

    assert Enum.all?(reasons, fn {_, r} -> Pick.shown(r) =~ "reviewer_apart" end)
  end

  @tag scenario: "coding-loop/FR-188/S4"
  test "by default the reviewer runs on the coder's provider when it alone is free",
       %{dir: dir} do
    pool = pool!(dir, ["p4-claude-a"])
    coder = %{name: "p4-claude-a", kind: :claude_cli}

    assert review_turn(dir, pool, coder: coder) == "p4-claude-a"
  end

  @tag scenario: "coding-loop/FR-188/S5"
  test "a placement naming an undeclared provider refuses the start naming it", %{dir: dir} do
    config =
      Lagrange.Loop.Config.validate(placement: [coder: [providers: ["claude-z"]]])

    reasons =
      Preflight.run(
        %{root: dir, changes: ["c"], base: "main", config: config, env: %{}},
        database: fn -> :ok end
      )

    assert Enum.any?(reasons, &(&1 =~ "`claude-z`"))
    assert Pick.unknown([coder: [providers: ["default"]]], ["default"], Providers.kinds()) == []
  end
end
