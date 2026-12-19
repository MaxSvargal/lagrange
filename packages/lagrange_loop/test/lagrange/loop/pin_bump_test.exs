# protects: coding-loop/FR-653 the watch moves a product's Lagrange pin to
# each new stable tag through the product's gates; coding-loop/FR-10315 a failed
# tag is tried again an hour later, three tries in all.
defmodule Lagrange.Loop.PinBumpTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, PinBump}
  alias Lagrange.Loop.Store.Event

  @tag_name "stable-2026-11-20"
  @key "pin-bump:" <> @tag_name

  defp lock(url, sha),
    do: """
    %{
      "lagrange": {:git, "#{url}", "#{sha}", [ref: "#{sha}"]},
    }
    """

  # A fixture Lagrange repository with commits A and B, B tagged `@tag_name`
  # unless `tag:` names another commit or `nil`.
  defp lagrange!(dir, opts \\ []) do
    repo = Path.join(dir, "lagrange")
    File.mkdir_p!(repo)
    git!(repo, ["init", "-q", "-b", "main"])
    git!(repo, ["config", "user.email", "l@example.com"])
    git!(repo, ["config", "user.name", "L"])
    git!(repo, ["config", "commit.gpgsign", "false"])

    shas =
      for name <- ~w(a b) do
        write!(repo, name, name)
        git!(repo, ["add", "-A"])
        git!(repo, ["commit", "-q", "-m", name])
        commit(repo, "HEAD")
      end

    [a, b] = shas

    case Keyword.get(opts, :tag, :b) do
      nil -> :ok
      :a -> git!(repo, ["tag", "-a", @tag_name, "-m", "stable", a])
      :b -> git!(repo, ["tag", "-a", @tag_name, "-m", "stable", b])
    end

    {repo, a, b}
  end

  # A product locked at `at` of `lagrange`, with `deps/lagrange` cloned at it.
  defp product!(dir, lagrange, at) do
    root =
      repo!(dir, %{}, files: %{"mix.lock" => lock(lagrange, at), ".gitignore" => "/deps\n/tmp\n"})

    deps = Path.join(root, "deps/lagrange")
    git!(root, ["clone", "-q", lagrange, deps])
    git!(deps, ["checkout", "-q", at])
    root
  end

  defp upgrade(lagrange, result) do
    test = self()

    fn dir, tag ->
      send(test, {:upgrade, tag})

      case result do
        {:ok, sha} ->
          write!(dir, "mix.lock", lock(lagrange, sha))
          write!(dir, "tmp/lagrange_upgrade_message.txt", "Move Lagrange to #{tag}\n")
          {~s({"steps":[{"step":"precommit","result":"ok"}]}\n), 0}

        {:failed, step} ->
          json =
            ~s({"steps":[{"step":"deps.get","result":"ok"},{"step":"#{step}","result":"failed","exit":1,"output":"1 test, 1 failure"}]})

          {"compiling\n" <> json <> "\n", 1}
      end
    end
  end

  defp pass(_wt), do: %{passed: true, findings: []}

  defp opts(dir, upgrade, grade),
    do: [upgrade: upgrade, grade: grade, prepare: false, worktrees: Path.join(dir, "wt")]

  defp bump(root, opts), do: PinBump.tick(root, "main", [finish_gate: "precommit"], opts)

  defp bumps(root),
    do:
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.read!()
      |> Enum.filter(&(&1.kind == "pin_bump"))

  defp items(root), do: root |> Inbox.items() |> Enum.filter(&(&1.key == @key))

  defp locked(root), do: git!(root, ["show", "main:mix.lock"])

  @tag scenario: "coding-loop/FR-653/S1"
  test "a new stable tag lands one pin commit", %{dir: dir} do
    {lagrange, a, b} = lagrange!(dir)
    root = product!(dir, lagrange, a)
    before = commit(root, "main")
    opts = opts(dir, upgrade(lagrange, {:ok, b}), &pass/1)

    assert {:landed, %{tag: @tag_name}} = bump(root, opts)
    assert bump(root, opts) == :current

    assert locked(root) =~ b
    assert git!(root, ["rev-list", "--first-parent", "--count", before <> "..main"]) == "1"
    assert git!(root, ["log", "-1", "--format=%B", "main^2"]) =~ "Move Lagrange to #{@tag_name}"
    assert [event] = bumps(root)
    assert event.data["tag"] == @tag_name and event.data["outcome"] == "landed"
    assert items(root) == []
    assert_received {:upgrade, @tag_name}
    refute_received {:upgrade, _}
  end

  @tag scenario: "coding-loop/FR-653/S2"
  test "a red upgrade step leaves the pin and opens one item", %{dir: dir} do
    {lagrange, a, _b} = lagrange!(dir)
    root = product!(dir, lagrange, a)
    before = commit(root, "main")
    opts = opts(dir, upgrade(lagrange, {:failed, "precommit"}), &pass/1)

    assert {:failed, %{step: "precommit"}} = bump(root, opts)
    assert bump(root, opts) == :tried

    assert commit(root, "main") == before
    assert locked(root) =~ a
    assert [item] = items(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "precommit"
    assert item.data["output"] =~ "1 test, 1 failure"
    assert_received {:upgrade, @tag_name}
    refute_received {:upgrade, _}
  end

  @tag scenario: "coding-loop/FR-653/S3"
  test "a red finish gate leaves the pin and opens one item", %{dir: dir} do
    {lagrange, a, b} = lagrange!(dir)
    root = product!(dir, lagrange, a)
    before = commit(root, "main")

    red = fn _wt ->
      %{
        passed: false,
        findings: [
          %{step: "test", file: "test/a_test.exs", line: 3, message: "1 failure", fix: nil}
        ]
      }
    end

    assert {:failed, %{step: "test"}} = bump(root, opts(dir, upgrade(lagrange, {:ok, b}), red))

    assert commit(root, "main") == before
    assert [item] = items(root)
    assert item.reason =~ "test"
    assert git!(root, ["show", "lagrange-pin/#{@tag_name}:mix.lock"]) =~ b
  end

  @tag scenario: "coding-loop/FR-653/S4"
  test "nothing to move runs nothing", %{dir: dir} do
    no_pin = repo!(Path.join(dir, "none"), %{})

    cases = [
      no_pin,
      (fn ->
         {l, a, _} = lagrange!(Path.join(dir, "untagged"), tag: nil)
         product!(Path.join(dir, "untagged"), l, a)
       end).(),
      (fn ->
         {l, _, b} = lagrange!(Path.join(dir, "same"))
         product!(Path.join(dir, "same"), l, b)
       end).(),
      (fn ->
         {l, _, b} = lagrange!(Path.join(dir, "older"), tag: :a)
         product!(Path.join(dir, "older"), l, b)
       end).()
    ]

    for root <- cases do
      result = bump(root, opts(dir, upgrade("unused", {:ok, "unused"}), &pass/1))
      assert result in [:off, :current], "#{root}: #{inspect(result)}"
      assert bumps(root) == []
      assert items(root) == []
    end

    assert bump(no_pin, []) == :off
    refute_received {:upgrade, _}
    assert tick(no_pin).pin_bump == :off
  end

  @tag scenario: "coding-loop/FR-10315/S2"
  test "a failed tag is tried again an hour later, three tries in all", %{dir: dir} do
    {lagrange, a, _b} = lagrange!(dir)
    root = product!(dir, lagrange, a)
    opts = opts(dir, upgrade(lagrange, {:failed, "deps.get"}), &pass/1)
    later = fn n -> opts ++ [now: DateTime.add(DateTime.utc_now(), n * 3601)] end

    assert {:failed, _} = bump(root, opts)
    assert bump(root, opts) == :tried
    assert {:failed, _} = bump(root, later.(1))
    assert {:failed, _} = bump(root, later.(2))
    assert bump(root, later.(3)) == :tried

    assert length(bumps(root)) == 3
    assert locked(root) =~ a
    assert [_item] = items(root)
  end
end
