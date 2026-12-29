# protects: coding-loop/FR-591 every steward pass records steward_pass, and a watch whose profile names the steward keeps one steward_silent item while no pass is newer than steward_silent_minutes and no hold stands, naming the last pass, the unit's result and its journal tail
defmodule Lagrange.Loop.StewardSilentTest do
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase, only: [steward_setup: 1, pass: 1]

  alias Lagrange.Loop.{Config, HostProfile, Inbox, Silences}
  alias Lagrange.Loop.Steward.Pause
  alias Lagrange.Loop.Store.Event

  setup %{dir: dir} do
    root =
      repo!(dir, %{"c" => planned()},
        config: "[on_wait: \"cat >> #{dir}/on_wait.log; echo >> #{dir}/on_wait.log\"]"
      )

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    script(bin, "systemctl", """
    #!/bin/sh
    echo "Result=exec-condition"
    echo "ExecMainStatus=1"
    """)

    script(bin, "journalctl", """
    #!/bin/sh
    echo "lagrange-steward.service: Skipped due to unmet condition check"
    """)

    {:ok,
     root: root,
     config: Config.load(root),
     path: bin <> ":" <> System.get_env("PATH", ""),
     on: profile(dir, "[steward: [every_minutes: 5]]"),
     off: profile(dir, "[slots: 2]")}
  end

  defp script(bin, name, body) do
    file = Path.join(bin, name)
    File.write!(file, body)
    File.chmod!(file, 0o755)
  end

  defp profile(dir, terms) do
    checkout = Path.join(dir, "checkout")
    File.mkdir_p!(checkout)
    file = Path.join(dir, "host-#{System.unique_integer([:positive])}.exs")
    File.write!(file, terms)
    {:ok, profile} = HostProfile.load(checkout, %{"LAGRANGE_LOOP_HOST" => file})
    profile
  end

  defp pass!(dir) do
    Ash.create!(
      Event,
      %{
        repo_root: Path.join(dir, "steward/lagrange"),
        kind: "steward_pass",
        data: %{"shadow" => false, "outcomes" => %{}}
      },
      action: :record
    )
  end

  defp tick(ctx, profile, now) do
    Silences.steward_silent(ctx.root, %{now: now}, ctx.config, profile: profile, path: ctx.path)
  end

  defp items(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "steward_silent"))

  defp notified(dir) do
    case File.read(Path.join(dir, "on_wait.log")) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.map(&JSON.decode!/1)
        |> Enum.filter(&(&1["kind"] == "steward_silent"))

      _ ->
        []
    end
  end

  defp minutes(at, m), do: DateTime.add(at, m * 60, :second)

  @tag scenario: "coding-loop/FR-591/S1"
  test "a skipped unit opens one item naming the last pass, the result and the journal",
       ctx do
    last = pass!(ctx.dir)

    assert tick(ctx, ctx.on, minutes(last.inserted_at, 29)) == :quiet
    assert items(ctx.root) == []

    assert tick(ctx, ctx.on, minutes(last.inserted_at, 31)) == :silent
    assert [item] = items(ctx.root)
    assert item.addressee == "orchestrator"
    stamp = last.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    assert item.reason =~ stamp
    assert item.reason =~ "lagrange-steward.service"
    assert item.reason =~ "Result=exec-condition"
    assert item.reason =~ "Skipped due to unmet condition check"
    assert [_] = notified(ctx.dir)

    tick(ctx, ctx.on, minutes(last.inserted_at, 32))
    assert [again] = items(ctx.root)
    assert {again.id, again.seen} == {item.id, item.seen + 1}
    assert [_] = notified(ctx.dir)
  end

  @tag scenario: "coding-loop/FR-591/S1"
  test "no pass ever names never, and a missing journalctl reads unavailable", ctx do
    bin = ctx.path |> String.split(":") |> hd()
    File.rm!(Path.join(bin, "journalctl"))
    tick(%{ctx | path: bin}, ctx.on, DateTime.utc_now())

    assert [item] = items(ctx.root)
    assert item.reason =~ "since never"
    assert item.reason =~ "unavailable"
  end

  @tag scenario: "coding-loop/FR-591/S2"
  test "a held steward opens nothing", ctx do
    last = pass!(ctx.dir)
    :ok = Pause.pause(ctx.root, "orchestrator", "looking")

    assert tick(ctx, ctx.on, minutes(last.inserted_at, 31)) == :quiet
    assert items(ctx.root) == []
  end

  @tag scenario: "coding-loop/FR-591/S3"
  test "a newer pass closes the item", ctx do
    last = pass!(ctx.dir)
    tick(ctx, ctx.on, minutes(last.inserted_at, 31))
    assert [_] = items(ctx.root)

    newer = pass!(ctx.dir)
    assert tick(ctx, ctx.on, minutes(newer.inserted_at, 1)) == :quiet
    assert items(ctx.root) == []
  end

  @tag scenario: "coding-loop/FR-591/S3"
  test "a hold closes an open item", ctx do
    last = pass!(ctx.dir)
    tick(ctx, ctx.on, minutes(last.inserted_at, 31))
    assert [_] = items(ctx.root)

    :ok = Pause.pause(ctx.root, "person", "looking")
    tick(ctx, ctx.on, minutes(last.inserted_at, 32))
    assert items(ctx.root) == []
  end

  @tag scenario: "coding-loop/FR-591/S4"
  test "a profile without the steward opens nothing", ctx do
    assert tick(ctx, ctx.off, DateTime.utc_now()) == :quiet
    assert tick(ctx, nil, DateTime.utc_now()) == :quiet
    assert items(ctx.root) == []
  end

  test "steward_silent_minutes overrides six times the period", ctx do
    last = pass!(ctx.dir)
    config = put_in(ctx.config, [:health, :steward_silent_minutes], 60)

    assert Silences.steward_silent(ctx.root, %{now: minutes(last.inserted_at, 31)}, config,
             profile: ctx.on,
             path: ctx.path
           ) == :quiet
  end

  @tag scenario: "coding-loop/FR-591/S1"
  test "a pass records steward_pass, a held pass too", %{dir: dir} do
    s = steward_setup(Path.join(dir, "s"))
    passes = fn -> Enum.filter(Ash.read!(Event), &(&1.kind == "steward_pass")) end

    pass(s)
    assert [first] = passes.()
    assert first.data["shadow"] == false
    assert first.data["hold"] == nil
    assert is_map(first.data["outcomes"])

    :ok = Pause.pause(s.root, "person", "looking")
    assert [{"paused", _}] = pass(s)
    assert [_, held] = Enum.sort_by(passes.(), & &1.seq)
    assert held.data["hold"] =~ "paused by person"
  end
end
