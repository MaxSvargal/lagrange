defmodule Lagrange.Loop.MainRepairTest do
  # protects: coding-loop/FR-2230 a failed proof of main keeps one repair item per
  # sha with its log, superseded by a newer sha and closed by a green proof;
  # coding-loop/FR-2231 the item starts one normal loop session from a branch of
  # the base head holding the generated change, never two at once, at most twice;
  # coding-loop/FR-2232 the health pass alerts on a late or twice failed repair.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, MainRepair}
  alias Lagrange.Loop.Store.{Event, Loop}

  setup %{tmp_dir: dir} do
    root = repo!(dir, %{})
    mirror = Path.join(dir, "mirror.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", mirror])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "origin", "main"])
    {:ok, root: root, mirror: mirror, dir: dir}
  end

  defp failed!(ctx, sha, log \\ "/srv/prepush/x.log"),
    do: File.write!(Path.join(ctx.mirror, "lagrange-green-failed"), "#{sha}\t#{log}\n")

  defp full!(ctx, row), do: File.write!(Path.join(ctx.mirror, "lagrange-green-full"), row <> "\n")

  defp green!(ctx), do: File.rm(Path.join(ctx.mirror, "lagrange-green-failed"))

  defp repair(ctx, opts \\ []) do
    test = self()

    start = fn _root, request ->
      send(test, {:repair, request})
      {:ok, request.change}
    end

    MainRepair.tick(ctx.root, "main", Keyword.merge([start: start], opts))
  end

  defp items(ctx), do: MainRepair.items(ctx.root)

  defp loop!(root, change, outcome) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    if outcome, do: Ash.update!(loop, %{outcome: outcome}, action: :finish), else: loop
  end

  defp repair_events(root, kind) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(&1.kind == kind))
  end

  @tag scenario: "coding-loop/FR-2230/S1"
  test "a failed proof opens one item with its log and starts one session", ctx do
    failed!(ctx, "abc123def4567890")

    assert {:started, "repair-main-abc123def-1"} = repair(ctx)
    assert {:running, _} = loop!(ctx.root, "repair-main-abc123def-1", nil) && repair(ctx)

    assert [item] = items(ctx)
    assert item.key == "main-repair:abc123def4567890"
    assert item.evidence == "/srv/prepush/x.log"
    assert item.data["log"] == "/srv/prepush/x.log"
    assert item.data["changes"] == ["repair-main-abc123def-1"]
    assert_received {:repair, %{sha: "abc123def4567890", base: "main"}}
    refute_received {:repair, _}
  end

  @tag scenario: "coding-loop/FR-2230/S2"
  test "a failed whole proof row opens the item without the marker", ctx do
    full!(ctx, "fee1234567890\tfailed /srv/full.log")
    assert {:started, _} = repair(ctx)
    assert [%{data: %{"sha" => "fee1234567890", "log" => "/srv/full.log"}}] = items(ctx)

    full!(ctx, "fee1234567890\tpassed")
    assert repair(ctx) == :green
    assert items(ctx) == []
  end

  @tag scenario: "coding-loop/FR-10023/S1"
  test "the culprit the check named reaches the repair item and its change", ctx do
    culprit = Path.join(ctx.mirror, "lagrange-green-culprit")
    full!(ctx, "fee1234567890\tfailed /srv/full.log")
    File.write!(culprit, "0ther1234567890\tc0ffee1234567890\tbeta\n")

    assert {:started, _} = repair(ctx)
    assert [item] = items(ctx)
    refute Map.has_key?(item.data, "culprit")
    assert_received {:repair, %{culprit: nil}}

    File.write!(culprit, "fee1234567890\tc0ffee1234567890\talpha\n")
    repair(ctx)

    assert [item] = items(ctx)
    assert item.data["culprit"] == "c0ffee1234567890"
    assert item.data["culprit_changes"] == ["alpha"]
    assert item.reason =~ "culprit c0ffee123456 of alpha"

    request = %{
      sha: "fee1234567890",
      log: "/srv/full.log",
      change: "repair-main-fee123456-2",
      culprit: "c0ffee1234567890",
      culprit_changes: ["alpha"]
    }

    files = MainRepair.files(request)
    proposal = files["openspec/changes/repair-main-fee123456-2/proposal.md"]
    tasks = files["openspec/changes/repair-main-fee123456-2/tasks.md"]

    for text <- [proposal, tasks] do
      assert text =~ "culprit commit `c0ffee1234567890` of `alpha`"
      assert text =~ "never revert it"
    end

    refute MainRepair.files(%{request | culprit: nil})[
             "openspec/changes/repair-main-fee123456-2/proposal.md"
           ] =~ "culprit"
  end

  @tag scenario: "coding-loop/FR-2231/S1"
  test "a repair change from a 2 MB log and a 3000-file diff stays inside the soft share", ctx do
    log = Path.join(ctx.dir, "big.log")
    wide = String.duplicate("x", 50_000)
    File.write!(log, String.duplicate("line of a check log\n", 100_000) <> wide <> "\n" <> wide)
    diff = for n <- 1..3000, do: "lib/very/long/path/to/file_#{n}.ex"

    files =
      MainRepair.files(%{
        sha: "fee1234567890",
        log: log <> " " <> Enum.join(diff, " "),
        change: "repair-main-x-1",
        culprit: "c0ffee1234567890",
        culprit_changes: ["alpha"]
      })

    bytes = files |> Map.values() |> Enum.map(&byte_size/1) |> Enum.sum()
    assert bytes < 20_000
    assert String.valid?(Enum.join(Map.values(files)))
    assert Map.fetch!(files, "openspec/changes/repair-main-x-1/tasks.md") =~ log
  end

  @tag scenario: "coding-loop/FR-10025/S1"
  test "the generated repair change writes no contract, a path an agent's readonly guard holds" do
    files =
      MainRepair.files(%{sha: "fee1234567890", log: "/srv/full.log", change: "repair-main-x-1"})

    assert files |> Map.keys() |> Enum.map(&Path.basename/1) |> Enum.sort() ==
             [".openspec.yaml", "proposal.md", "tasks.md"]

    assert files["openspec/changes/repair-main-x-1/.openspec.yaml"] =~ "skip_specs: true"
  end

  @tag scenario: "coding-loop/FR-2230/S3"
  test "a newer failing sha supersedes the item and keeps the time main turned red", ctx do
    failed!(ctx, "aaa111")
    repair(ctx, now: ~U[2026-12-07 08:00:00Z])
    [old] = items(ctx)
    loop!(ctx.root, "repair-main-aaa111-1", nil)

    failed!(ctx, "bbb222")
    assert {:running, "repair-main-aaa111-1"} = repair(ctx, now: ~U[2026-12-07 09:00:00Z])

    assert [new] = items(ctx)
    assert new.key == "main-repair:bbb222"
    assert new.data["red_since"] == old.data["red_since"]

    assert [%{data: %{"sha" => "aaa111", "by" => "bbb222"}}] =
             repair_events(ctx.root, "main_repair_superseded")
  end

  @tag scenario: "coding-loop/FR-2230/S4"
  test "a green proof closes the item", ctx do
    failed!(ctx, "abc123")
    repair(ctx)
    green!(ctx)

    assert repair(ctx) == :green
    assert items(ctx) == []

    assert [%{data: %{"key" => "main-repair:abc123"}}] =
             repair_events(ctx.root, "main_repair_green")
  end

  @tag scenario: "coding-loop/FR-2231/S2"
  test "a landed session starts no other; two unlanded sessions stop the starts", ctx do
    failed!(ctx, "abc123")
    assert {:started, first} = repair(ctx)
    loop!(ctx.root, first, :converged)
    assert {:landed, ^first} = repair(ctx)

    failed!(ctx, "def456")
    assert {:started, one} = repair(ctx)
    loop!(ctx.root, one, :waiting)
    assert {:started, two} = repair(ctx)
    assert two == "repair-main-def456-2"
    loop!(ctx.root, two, :failed)

    assert {:failed, "main-repair:def456"} = repair(ctx)
    assert [%{data: %{"failures" => 2}}] = items(ctx)
  end

  @tag scenario: "coding-loop/FR-2231/S3"
  test "a start that fails is named on the item and tried again", ctx do
    failed!(ctx, "abc123")
    assert {:error, "no units"} = repair(ctx, start: fn _, _ -> {:error, "no units"} end)
    assert [item] = items(ctx)
    assert item.reason =~ "did not start"
    assert item.data["changes"] == []
    assert {:started, "repair-main-abc123-1"} = repair(ctx)
  end

  @tag scenario: "coding-loop/FR-2231/S1"
  test "the session's branch is the base head and one commit of the approved change", ctx do
    log = Path.join(ctx.dir, "proof.log")
    File.write!(log, Enum.map_join(1..60, "\n", &"line #{&1}"))
    head = git!(ctx.root, ["rev-parse", "main"])
    request = %{sha: "abc123", log: log, base: "main", change: "repair-main-abc123-1"}

    assert {:ok, "repair/repair-main-abc123-1"} = MainRepair.prepare(ctx.root, request)
    assert git!(ctx.root, ["rev-parse", "repair/repair-main-abc123-1^"]) == head
    assert git!(ctx.root, ["status", "--porcelain"]) == ""

    dir = "repair/repair-main-abc123-1:openspec/changes/repair-main-abc123-1/"
    tasks = git!(ctx.root, ["show", dir <> "tasks.md"])
    assert tasks =~ "- [ ] 1.1 Make main green again"
    assert tasks =~ "never skip, quarantine or exclude a test"
    assert tasks =~ "line 60"
    refute tasks =~ "line 20\n"
    assert git!(ctx.root, ["show", dir <> ".openspec.yaml"]) =~ "status: approved"

    assert git!(ctx.root, ["log", "-1", "--format=%B", "repair/repair-main-abc123-1"]) =~
             "Approval-Rule: coding-loop/FR-2231"
  end

  test "the generated change names the schema of the product's openspec config", ctx do
    File.mkdir_p!(Path.join(ctx.root, "openspec"))
    File.write!(Path.join(ctx.root, "openspec/config.yaml"), "# product\nschema: resher\n")
    git!(ctx.root, ["add", "openspec/config.yaml"])
    git!(ctx.root, ["commit", "-q", "-m", "Name the product schema"])
    request = %{sha: "abc124", log: "/nowhere.log", base: "main", change: "repair-main-abc124-1"}

    assert {:ok, branch} = MainRepair.prepare(ctx.root, request)

    yaml =
      git!(ctx.root, ["show", branch <> ":openspec/changes/repair-main-abc124-1/.openspec.yaml"])

    assert yaml =~ ~r/^schema: resher$/m
    assert yaml =~ "skip_specs: true"
  end

  @tag scenario: "coding-loop/FR-2232/S1"
  test "the health pass alerts on a late repair and on two failed sessions", ctx do
    failed!(ctx, "abc123")
    repair(ctx, now: ~U[2026-12-07 08:00:00Z])
    repo = HealthPass.repository(ctx.root)
    config = [health: [red_minutes: 120]]

    pass =
      &HealthPass.run(ctx.root,
        log: Path.join(ctx.dir, "d.tsv"),
        units: nil,
        config: config,
        now: &1
      )

    refute ("alert:main-repair:red:" <> repo) in pass.(~U[2026-12-07 09:59:00Z]).opened
    assert ("alert:main-repair:red:" <> repo) in pass.(~U[2026-12-07 10:00:00Z]).opened

    for n <- 1..2, do: loop!(ctx.root, "repair-main-abc123-#{n}", :failed) && repair(ctx)
    assert {:failed, _} = repair(ctx)
    assert ("alert:main-repair:failed:" <> repo) in pass.(~U[2026-12-07 10:01:00Z]).opened

    green!(ctx)
    repair(ctx)
    resolved = pass.(~U[2026-12-07 10:02:00Z]).resolved
    assert ("alert:main-repair:red:" <> repo) in resolved
    assert ("alert:main-repair:failed:" <> repo) in resolved
  end
end
