# protects: coding-loop/FR-12296 a pause of the whole loop holds every start of an agent the watch makes
defmodule Lagrange.Loop.PauseEveryStartTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "changes the working directory of the whole VM"

  import ExUnit.CaptureIO
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.{Accounts, Decide, Inbox, MainRepair, TrainReview}
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  setup %{dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    script!(bin, "systemd-run", ~S{printf '%s\n' "$*" >> "$(dirname "$0")/calls"})

    script!(
      bin,
      "systemctl",
      ~S{case "$*" in *Version*) echo 255 ;; *ActiveState*) echo active ;; esac}
    )

    with_env(%{"PATH" => bin <> ":" <> System.get_env("PATH", "")})
    path = String.to_charlist(Lagrange.Env.get("PATH"))
    assert :os.find_executable(~c"systemd-run", path) == ~c"#{bin}/systemd-run"
    {:ok, bin: bin}
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body <> "\n")
    File.chmod!(path, 0o755)
  end

  # The units of agents started so far, by the kind their name gives.
  defp units(bin) do
    case File.read(Path.join(bin, "calls")) do
      {:ok, text} ->
        for [_, kind] <- Regex.scan(~r/--unit lagrange-(loop|answer|train-review)-/, text),
            do: kind

      {:error, :enoent} ->
        []
    end
  end

  defp loop!(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)

  defp pause!(root) do
    loop!(
      root,
      ~w(pause --by orchestrator --reason) ++ ["deploy window", "--lift", "the deploy ended"]
    )
  end

  defp lift!(root), do: loop!(root, ["resume", "--by", "orchestrator"])

  defp waiting!(root, change, attrs) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)
    Ash.update!(loop, %{outcome: :waiting}, action: :finish)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "loop/#{change}"},
      action: :start
    )
    |> Ash.update!(Map.merge(%{ask: "which table?"}, attrs), action: :park)
  end

  defp item(run) do
    [item] =
      Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> run.id and !&1.closed_at))

    item
  end

  @tag scenario: "coding-loop/FR-12296/S1"
  test "a new change waits for the lift", %{dir: dir, bin: bin} do
    root = repo!(dir, %{"c" => planned()})
    pause!(root)
    tick(root, start: :unit)
    assert units(bin) == []

    lift!(root)
    tick(root, start: :unit)
    assert units(bin) == ["loop"]
  end

  @tag scenario: "coding-loop/FR-12296/S2"
  test "a repair of a red main waits for the lift and counts no failure", %{dir: dir, bin: bin} do
    root = repo!(dir, %{})
    mirror = Path.join(dir, "mirror.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", mirror])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "origin", "main"])
    sha = commit(root, "main")
    File.write!(Path.join(mirror, "lagrange-green-failed"), "#{sha}\t/srv/prepush/x.log\n")
    pause!(root)

    for _ <- 1..3, do: tick(root, start: :unit)

    assert units(bin) == []
    assert [%{data: %{"failures" => 0, "changes" => []}} = item] = MainRepair.items(root)
    assert item.reason =~ "paused by orchestrator: deploy window"

    lift!(root)
    assert {:started, "repair-main-" <> _} = tick(root, start: :unit).main_repair
    assert units(bin) == ["loop"]
  end

  @tag scenario: "coding-loop/FR-12296/S3"
  test "the review of a train waits for the lift", %{dir: dir, bin: bin} do
    root = repo!(dir, %{})
    assert tick(root, start: :unit).train_review == :current
    lands!(root, [{"lib/till.ex", "twice"}])
    pause!(root)

    assert {:waiting, "paused by orchestrator" <> _} = tick(root, start: :unit).train_review
    assert units(bin) == []

    lift!(root)
    assert {:started, _} = tick(root, start: :unit).train_review
    assert units(bin) == ["train-review"]
  end

  if System.find_executable("flock") == nil, do: @tag(skip: "the review's lock is flock(1)")
  @tag scenario: "coding-loop/FR-12296/S3"
  test "a review running at the pause starts no repair of its train and keeps the finding",
       %{dir: dir, bin: bin} do
    root = repo!(dir, %{}, config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]")
    tick(root, start: :unit)
    lands!(root, [{"lib/till.ex", "twice"}])
    pause!(root)

    finding = %{
      "file" => "lib/till.ex",
      "line" => 1,
      "message" => "the discount is taken twice",
      "severity" => "high",
      "area" => "money",
      "blocking" => true
    }

    assert {:reviewed, _} =
             TrainReview.run(root,
               dir: Path.join(dir, "reviews"),
               config: Lagrange.Loop.Config.load(root),
               pool: Accounts.pool(nil, config_dir: Path.join(dir, "account")),
               agent: ScriptedAgent,
               agent_opts: [script: ScriptedAgent.start([verdict("block", [finding])])]
             )

    assert units(bin) == []
    assert [%{reason: reason}] = for(i <- Inbox.rows(root), i.kind == "review", do: i)
    assert reason =~ "the discount is taken twice"
    assert reason =~ "paused by orchestrator"
  end

  @tag scenario: "coding-loop/FR-12296/S4"
  test "an answered run keeps its answer and gets it after the lift", %{dir: dir, bin: bin} do
    root = repo!(dir, %{})
    run = waiting!(root, "c1", %{})
    pause!(root)

    assert {:ok, :decided, _} =
             Decide.decide(root, {:run, run.id}, "go on", person: "ann", surface: "cli")

    for _ <- 1..4, do: tick(root, start: :unit)
    assert units(bin) == []
    assert %{decision: "go on", decided_by: "ann"} = item(run)
    assert Ash.get!(TaskRun, run.id).state == :waiting

    lift!(root)
    tick(root, start: :unit)
    assert units(bin) == ["answer"]
  end

  @tag scenario: "coding-loop/FR-12296/S4"
  test "a parked run the watch itself resumes waits for the lift", %{dir: dir, bin: bin} do
    root = repo!(dir, %{})
    run = waiting!(root, "c1", %{kind: "red_main"})
    File.mkdir_p!(Path.join(root, ".git/lagrange"))
    File.write!(Path.join(root, ".git/lagrange/main-static"), "#{commit(root, "main")}\tgreen\n")
    pause!(root)

    for _ <- 1..2, do: tick(root, start: :unit)
    assert units(bin) == []
    assert %{decision: "resume", decided_by: "rule:red-main"} = item(run)

    lift!(root)
    tick(root, start: :unit)
    assert units(bin) == ["answer"]
  end
end
