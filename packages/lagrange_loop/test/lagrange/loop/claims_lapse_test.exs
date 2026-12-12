defmodule Lagrange.Loop.ClaimsLapseTest do
  # protects: a claim whose holder stopped refreshing it stops keeping the
  # loop off its change on every host, the orchestrator hears of it once,
  # and a freeze holds whatever its age.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  alias Lagrange.Loop.{Claims, Inbox}

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    lane = Path.join(dir, "lane")
    git!(dir, ["clone", "-q", "-o", "server", remote, lane])
    git!(lane, ["checkout", "-q", "-b", "lane/c"])
    {remote, lane}
  end

  defp plant!(dir, remote, change, branch, host, root, minutes_ago, pid \\ "") do
    time =
      DateTime.utc_now() |> DateTime.add(-minutes_ago * 60, :second) |> DateTime.to_iso8601()

    file = Path.join(dir, "blob-#{change}")
    File.write!(file, Enum.join([branch, host, root, time, "n#{change}", pid], "\n") <> "\n")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
  end

  defp claim_time(remote, change) do
    text =
      git!(Path.dirname(remote), ["--git-dir", remote, "cat-file", "-p", "refs/claims/#{change}"])

    [holder, _host, _root, time | _] = String.split(text, "\n")
    {:ok, at, _} = DateTime.from_iso8601(time)
    {holder, at}
  end

  defp lapse_items(root), do: Enum.filter(Inbox.items(root), &((&1.key || "") =~ "claim_lapsed"))

  defp host, do: System.cmd("hostname", []) |> elem(0) |> String.trim()

  defp mix_loop(dir, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  @tag scenario: "coding-loop/FR-344/S1"
  test "a claim of another host that was not refreshed lapses and is reported once", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => planned()})
    {remote, _lane} = shared!(dir, root)
    plant!(dir, remote, "c", "lane/old", "laptop", "/elsewhere/lane", 7 * 60)

    assert tick(root).start == [["c"]]
    assert [item] = lapse_items(root)
    assert item.addressee == "orchestrator"
    assert item.change == "c"
    assert item.reason =~ "lane/old"
    assert item.reason =~ "laptop"
    assert item.reason =~ "last refreshed"

    tick(root)
    assert length(lapse_items(root)) == 1
  end

  @tag scenario: "coding-loop/FR-344/S2"
  test "a refreshed claim of another host holds", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, _lane} = shared!(dir, root)
    plant!(dir, remote, "c", "lane/live", "laptop", "/elsewhere/lane", 20)

    decision = tick(root)

    assert decision.start == []
    assert Claims.read(root)["c"] == "lane/live on laptop"
    assert lapse_items(root) == []
  end

  @tag scenario: "coding-loop/FR-344/S3"
  test "a freeze never lapses", %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "c", "freeze/foundations", host(), Path.join(dir, "none"), 30 * 24 * 60)
    plant!(dir, remote, "d", "freeze/foundations", "laptop", "/elsewhere", 30 * 24 * 60)

    assert tick(root).start == []

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["claim", "c"]) end
    assert error.message =~ "freeze/foundations"
    assert Claims.read(root)["d"] == "freeze/foundations on laptop"
    assert lapse_items(root) == []
  end

  @tag scenario: "coding-loop/FR-344/S4"
  test "the watch and a task commit refresh the claims their holders hold", %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "d", "lane/c", host(), lane, 2 * 60)

    assert tick(root).start == [["c"]]
    plant!(dir, remote, "c", Claims.loop(root), host(), root, 2 * 60, System.pid())

    tick(root)
    :ok = Gatehouse.OpenSpec.ChangeClaim.refresh(lane, "d")

    for {change, holder} <- [{"c", Claims.loop(root)}, {"d", "lane/c"}] do
      {held_by, at} = claim_time(remote, change)
      assert held_by == holder
      assert DateTime.diff(DateTime.utc_now(), at) < 60
    end
  end

  @tag scenario: "coding-loop/FR-344/S2"
  test "the holder's own claim command refreshes its claim", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "c", "lane/c", host(), lane, 5 * 60)

    mix_loop(lane, ["claim", "c"])

    {holder, at} = claim_time(remote, "c")
    assert holder == "lane/c"
    assert DateTime.diff(DateTime.utc_now(), at) < 60
  end

  defp claimed(remote) do
    Path.dirname(remote)
    |> git!(["--git-dir", remote, "for-each-ref", "--format=%(refname:lstrip=2)", "refs/claims/"])
    |> String.split("\n", trim: true)
  end

  defp shell_lines do
    for {:mix_shell, :info, [line]} <- Process.info(self(), :messages) |> elem(1), do: line
  end

  @tag scenario: "coding-loop/FR-345/S1"
  test "a forced release drops several changes in one call", %{dir: dir} do
    root = repo!(dir, %{"a" => planned()})
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "a", "lane/old", "laptop", "/x", 10)
    plant!(dir, remote, "b", "lane/old", "laptop", "/x", 10)
    plant!(dir, remote, "c", "lane/live", "laptop", "/y", 10)

    mix_loop(lane, ["release", "--force", "a", "b", "c", "d"])

    assert claimed(remote) == []
    lines = shell_lines()
    assert "dropped the claim on a held by lane/old on laptop" in lines
    assert "dropped the claim on c held by lane/live on laptop" in lines
    assert "d is not claimed" in lines
  end

  @tag scenario: "coding-loop/FR-345/S2"
  test "release --holder drops exactly one holder's claims", %{dir: dir} do
    root = repo!(dir, %{"a" => planned()})
    {remote, lane} = shared!(dir, root)
    old = for n <- 1..40, do: "old#{n}"
    for change <- old, do: plant!(dir, remote, change, "lane/old", "laptop", "/x", 10)

    for change <- ["live1", "live2"],
        do: plant!(dir, remote, change, "lane/live", host(), "/y", 10)

    mix_loop(lane, ["release", "--holder", "lane/old"])

    assert Enum.sort(claimed(remote)) == ["live1", "live2"]
    lines = shell_lines()

    for change <- old,
        do: assert("dropped the claim on #{change} held by lane/old on laptop" in lines)

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["release", "--holder", "lane/none"]) end
    assert error.message =~ "no claim names lane/none"
    assert Enum.sort(claimed(remote)) == ["live1", "live2"]
  end

  @tag scenario: "coding-loop/FR-345/S3"
  test "a freeze is dropped only by its exact holder name", %{dir: dir} do
    root = repo!(dir, %{"a" => planned()})
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "a", "freeze/foundations", "laptop", "/x", 10)

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["release", "--force", "a"]) end
    assert error.message =~ "freeze/foundations"
    assert claimed(remote) == ["a"]

    mix_loop(lane, ["release", "--holder", "freeze/foundations"])
    assert claimed(remote) == []
  end

  @tag scenario: "coding-loop/FR-345/S4"
  test "a release the remote refuses for one change still drops the others", %{dir: dir} do
    root = repo!(dir, %{"a" => planned()})
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "a", "lane/old", "laptop", "/x", 10)
    plant!(dir, remote, "b", "lane/old", "laptop", "/x", 10)

    hook = Path.join([remote, "hooks", "pre-receive"])

    File.write!(hook, """
    #!/bin/sh
    while read old new ref; do
      [ "$ref" = refs/claims/a ] && { echo "refs/claims/a is kept" >&2; exit 1; }
    done
    exit 0
    """)

    File.chmod!(hook, 0o755)

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["release", "--force", "a", "b"]) end
    assert error.message =~ "a: not dropped"
    assert claimed(remote) == ["a"]
    assert "dropped the claim on b held by lane/old on laptop" in shell_lines()
  end
end
