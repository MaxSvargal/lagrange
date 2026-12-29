# protects: coding-loop/FR-361 a green prepush row of a product's main stages it once per commit from the verdict, whether or not the row is watched, a failed deploy holds staging and opens an item, and a row older than the staged commit deploys nothing
# protects: coding-loop/FR-602 a host prepush row with status green stages main, a red or cancelled one stages nothing
defmodule Lagrange.Loop.StagingFromVerdictTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Staging}
  alias Lagrange.Loop.Store.Event

  @ref "refs/deploy/staging"
  @deploy ~s(["release-and-serve", "resher"])

  # A product with a deploy command and no watch of its own: nothing here ticks the watch.
  defp product!(dir, staging \\ "[deploy: #{@deploy}, quiet_minutes: 30]") do
    repo!(dir, %{"draft" => unplanned()},
      config: "[staging: #{staging}, models: [coder: \"opus\", fallback: \"sonnet\"]]"
    )
  end

  defp head(root), do: git!(root, ["rev-parse", "HEAD"])
  defp tree(root, sha), do: git!(root, ["rev-parse", sha <> "^{tree}"])
  defp later(minutes), do: DateTime.add(DateTime.utc_now(), minutes * 60, :second)

  defp next_commit!(root, subject) do
    git!(root, ["commit", "--allow-empty", "-q", "-m", subject])
    head(root)
  end

  defp green_row(root, sha),
    do: %{"gate" => "prepush", "status" => "ok", "commit" => sha, "tree" => tree(root, sha)}

  # The host's check of `sha`: its green row and the green pointer it moved.
  defp green!(root, sha) do
    :ok =
      Gatehouse.Verdicts.record(root, %{
        tree: tree(root, sha),
        gate: "prepush",
        status: "ok",
        commit: sha
      })

    git!(root, ["update-ref", "refs/remotes/origin/green", sha])
  end

  # A scripted host: every command is sent to the test; `answers` maps a command's head to its output and exit.
  defp host(answers) do
    test = self()

    fn argv, dir, env ->
      send(test, {:ran, argv, dir, env})

      Enum.find_value(answers, {"", 0}, fn {head, answer} ->
        List.starts_with?(argv, head) && answer
      end)
    end
  end

  @served [{["release-and-serve"], {"serving resher\ndigest 4f1c2a9e0b7d\n", 0}}]

  defp ran do
    receive do
      {:ran, argv, dir, _env} -> [{argv, dir} | ran()]
    after
      0 -> []
    end
  end

  defp deploys(runs), do: for({["release-and-serve" | args], dir} <- runs, do: {args, dir})

  defp stage(root, row, answers, opts \\ []),
    do: Staging.from_verdict(root, row, Keyword.merge([cmd: host(answers), now: later(31)], opts))

  defp landed!(root, sha) do
    Ash.create!(
      Event,
      %{repo_root: root, change: "shipped", kind: "landed", data: %{"merge" => sha}},
      action: :record
    )
  end

  describe "coding-loop/FR-361/S1" do
    @describetag scenario: "coding-loop/FR-361/S1"

    test "an unwatched product's green main is deployed once and a green serve row names it",
         %{dir: dir} do
      root = product!(dir)
      h = head(root)

      assert {:deployed, %{commit: ^h}} = stage(root, green_row(root, h), @served)

      assert [{["resher"], scratch}] = deploys(ran())
      assert scratch =~ "staging"
      assert Lagrange.Loop.Git.commit(root, @ref) == h

      serve = Gatehouse.Verdicts.fetch(root, tree(root, h), "serve")
      assert %{"status" => "ok", "commit" => ^h} = serve
    end

    test "a second green row of the same commit deploys nothing", %{dir: dir} do
      root = product!(dir)
      h = head(root)
      row = green_row(root, h)

      assert {:deployed, _} = stage(root, row, @served)
      assert {:waiting, reason} = stage(root, row, @served)

      assert reason =~ "already"
      assert length(deploys(ran())) == 1
    end

    test "the watch tick and the row deploy one commit once, whichever comes first",
         %{dir: dir} do
      root = product!(dir, "[host: :staging, deploy: #{@deploy}, quiet_minutes: 30]")
      h = head(root)
      landed!(root, h)
      green!(root, h)

      tick = fn ->
        Staging.tick(root, h, Lagrange.Loop.Config.load(root),
          now: later(31),
          cmd: host(@served),
          base: "main"
        )
      end

      assert {:deployed, %{commit: ^h}} = tick.()
      assert {:waiting, _} = stage(root, green_row(root, h), @served)
      assert length(deploys(ran())) == 1

      second = next_commit!(root, "two")
      green!(root, second)
      assert {:deployed, %{commit: ^second}} = stage(root, green_row(root, second), @served)
      assert {:waiting, _} = tick.()
      assert length(deploys(ran())) == 1
    end

    test "a row for a commit that is not on main deploys nothing", %{dir: dir} do
      root = product!(dir)
      git!(root, ["checkout", "-q", "-b", "side"])
      side = next_commit!(root, "side")
      git!(root, ["checkout", "-q", "main"])

      assert {:waiting, reason} = stage(root, green_row(root, side), @served)
      assert reason =~ "main"
      assert deploys(ran()) == []
    end

    test "a red row or a product without a deploy command deploys nothing", %{dir: dir} do
      root = product!(dir)
      h = head(root)

      assert {:waiting, _} = stage(root, %{green_row(root, h) | "status" => "failed"}, @served)
      assert deploys(ran()) == []

      other = Path.join(dir, "other")
      File.mkdir_p!(other)
      bare = product!(other, "[quiet_minutes: 30]")
      assert :off = stage(bare, green_row(bare, head(bare)), @served)
    end
  end

  describe "coding-loop/FR-361/S2" do
    @describetag scenario: "coding-loop/FR-361/S2"

    test "a failed deploy holds staging, opens an item naming the commit and deploys nothing more",
         %{dir: dir} do
      root = product!(dir)
      h = head(root)

      assert {:failed, %{commit: ^h, step: "deploy"}} =
               stage(root, green_row(root, h), [{["release-and-serve"], {"probe refused\n", 1}}])

      assert Staging.held(root) =~ "staging"
      assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "staging"))
      assert item.key == "staging:" <> h
      assert item.data["commit"] == h
      assert item.evidence =~ "log"

      serve = Gatehouse.Verdicts.fetch(root, tree(root, h), "serve")
      assert %{"status" => "failed", "failed" => [%{"step" => "deploy"}]} = serve
      ran()

      second = next_commit!(root, "two")
      assert {:waiting, reason} = stage(root, green_row(root, second), @served)
      assert reason =~ "hold"
      assert deploys(ran()) == []
    end
  end

  describe "coding-loop/FR-361/S3" do
    @describetag scenario: "coding-loop/FR-361/S3"

    test "a late green row of an ancestor of the staged commit deploys nothing", %{dir: dir} do
      root = product!(dir)
      c1 = head(root)
      c2 = next_commit!(root, "two")

      assert {:deployed, %{commit: ^c2}} = stage(root, green_row(root, c2), @served)
      ran()

      assert {:waiting, reason} = stage(root, green_row(root, c1), @served)

      assert reason =~ "older"
      assert deploys(ran()) == []
      assert Lagrange.Loop.Git.commit(root, @ref) == c2
    end
  end

  # A verdict row as the host's `lagrange-verdict end prepush SHA RUN 0` writes it.
  defp host_row(sha, status) do
    %{
      "row" => "verdict",
      "id" => "prepush:#{sha}:1",
      "run" => "1",
      "gate" => "prepush",
      "commit" => sha,
      "status" => status,
      "exit" => if(status == "green", do: 0, else: 1),
      "ended_at" => DateTime.to_iso8601(DateTime.utc_now())
    }
  end

  describe "coding-loop/FR-602/S1" do
    @describetag scenario: "coding-loop/FR-602/S1"

    test "coding-loop/FR-602/S1 a host prepush row with status green deploys main once",
         %{dir: dir} do
      root = product!(dir)
      h = head(root)

      assert {:deployed, %{commit: ^h}} = stage(root, host_row(h, "green"), @served)

      assert [{["resher"], _scratch}] = deploys(ran())
      assert Lagrange.Loop.Git.commit(root, @ref) == h
      assert %{"commit" => ^h} = Gatehouse.Verdicts.fetch(root, tree(root, h), "serve")
    end
  end

  describe "coding-loop/FR-602/S2" do
    @describetag scenario: "coding-loop/FR-602/S2"

    test "coding-loop/FR-602/S2 a red or cancelled host row waits and deploys nothing",
         %{dir: dir} do
      root = product!(dir)
      h = head(root)

      for status <- ["red", "cancelled"] do
        assert {:waiting, _} = stage(root, host_row(h, status), @served)
      end

      assert deploys(ran()) == []
      assert Lagrange.Loop.Git.commit(root, @ref) == nil
    end
  end
end
