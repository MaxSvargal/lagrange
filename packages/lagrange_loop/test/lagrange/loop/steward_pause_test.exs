defmodule Lagrange.Loop.StewardPauseTest do
  # protects: coding-loop/FR-516 the steward's hold and digest belong to the
  # repository's name, so a pause typed in one checkout stops a pass run from
  # another and a digest item written from one is listed from the other.
  use Lagrange.Loop.Case, async: false

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.{Digest, Pause, Repository}

  @answer [
    id: "answer-overflow",
    action: :answer,
    repo: "product",
    trigger: [row: "ask"],
    limits: [answer: "continue"]
  ]

  setup %{dir: dir} do
    ctx = steward_setup(dir)
    # A plain clone of the repository (the steward's checkout) and a lane
    # worktree of the first checkout under a name of its own.
    clone = Path.join([dir, "steward", "product"])
    File.mkdir_p!(Path.dirname(clone))
    git!(ctx.root, ["clone", "-q", ctx.root, clone])
    lane = Path.join([dir, "lanes", "lane-b"])
    File.mkdir_p!(Path.dirname(lane))
    git!(ctx.root, ["worktree", "add", "-q", "-b", "lane/b", lane])
    {:ok, Map.merge(ctx, %{clone: clone, lane: lane})}
  end

  defp loop!(root, args),
    do:
      File.cd!(root, fn ->
        ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
      end)

  test "the repository's name is the main working tree's, whatever the checkout", ctx do
    assert Repository.name(ctx.root) == "product"
    assert Repository.name(ctx.clone) == "product"
    assert Repository.name(ctx.lane) == "product"
    assert Repository.name(Path.join(ctx.dir, "no_such_checkout")) == "no_such_checkout"
  end

  @tag scenario: "coding-loop/FR-516/S1"
  test "a pause typed in a lane worktree stops a pass run from the steward's checkout", ctx do
    policy!(ctx, [@answer])
    row!(ctx, %{"row" => "ask", "id" => "ask:1", "run" => "run-1"})

    loop!(ctx.lane, ["pause", "--steward", "--by", "person", "--reason", "looking"])

    assert Pause.held(ctx.clone) =~ "paused by person: looking"
    assert [{"paused", text}] = pass(%{ctx | root: ctx.clone})
    assert text =~ "person"
    refute_received {:steward, _, _}

    assert loop!(ctx.root, ["resume", "--steward"]) =~ "lifted 1 steward hold"
    assert Pause.held(ctx.clone) == nil
    assert [{_, "answer done"}] = pass(%{ctx | root: ctx.clone})
    assert_received {:steward, {:answer, "continue"}, "ask:1"}
  end

  @tag scenario: "coding-loop/FR-516/S2"
  test "a digest item written from the steward's checkout is listed from another checkout once",
       ctx do
    # A policy that does not read escalates one entry to the digest.
    File.rm(ctx.policy)
    now = ~U[2026-11-14 10:00:00Z]

    assert [{"policy", {:error, _}}] = pass(%{ctx | root: ctx.clone}, now: now)
    pass(%{ctx | root: ctx.clone}, now: now)

    assert [item] = Enum.filter(Inbox.items(ctx.root), &(&1.kind == "steward"))
    assert [%{"kind" => "policy"}] = item.data["entries"]
    assert [%{"kind" => "policy"}] = Digest.entries(ctx.lane, now)

    # Control: another repository's digest is not listed here.
    other = Path.join(ctx.dir, "other")
    File.mkdir_p!(other)
    git!(other, ["init", "-q", "-b", "main"])
    entry = %{key: "k", kind: "budget", text: "capped"}
    Digest.add(other, now, entry, fn _ -> :ok end)

    assert [_] = Enum.filter(Inbox.items(ctx.root), &(&1.kind == "steward"))
    assert [_] = Enum.filter(Inbox.items(other), &(&1.kind == "steward"))
  end

  defp check!(root) do
    File.cd!(root, fn ->
      parent = self()

      err =
        ExUnit.CaptureIO.capture_io(:stderr, fn ->
          out =
            ExUnit.CaptureIO.capture_io(fn ->
              status =
                try do
                  Mix.Tasks.Lagrange.Loop.run(["steward", "--check"])
                  0
                catch
                  :exit, {:shutdown, code} -> code
                end

              send(parent, {:status, status})
            end)

          send(parent, {:out, out})
        end)

      assert_received {:status, status}
      assert_received {:out, out}
      {status, out, err}
    end)
  end

  @tag scenario: "coding-loop/FR-517/S2"
  test "the check exits 1 and names who paused while held, 0 once resumed, 255 when it cannot read",
       ctx do
    assert {0, "", ""} = check!(ctx.clone)

    loop!(ctx.lane, ["pause", "--steward", "--by", "person", "--reason", "looking"])
    assert {1, out, _} = check!(ctx.clone)
    assert out =~ "paused by person: looking"

    loop!(ctx.root, ["resume", "--steward"])
    assert {0, "", ""} = check!(ctx.clone)

    # An unreadable hold table is a failed unit, not a silent skip.
    Ecto.Adapters.SQL.query!(Lagrange.Loop.Repo, "ALTER TABLE holds RENAME TO holds_gone")
    assert {255, _, err} = check!(ctx.clone)
    assert err =~ "cannot be read"
  end
end
