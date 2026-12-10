# protects: coding-loop/FR-2254 hold, unhold and priority take several changes in one call and one commit, all or nothing
# protects: coding-loop/FR-2255 claim and release take several changes in one call, all or nothing
defmodule Lagrange.Loop.BatchSteerTest do
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  alias Gatehouse.OpenSpec.Metadata

  defp meta_at(root, ref, change) do
    path = "openspec/changes/#{change}/.openspec.yaml"
    {:ok, meta} = Metadata.parse(git!(root, ["show", "#{ref}:#{path}"]) <> "\n")
    meta
  end

  defp head(root), do: git!(root, ["rev-parse", "HEAD"])

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp refused!(root, args) do
    File.cd!(root, fn ->
      assert_raise Mix.Error, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end
    end)
  end

  defp three(dir), do: repo!(dir, %{"a" => planned(), "b" => planned(), "c" => planned()})

  @tag scenario: "coding-loop/FR-2254/S1"
  test "coding-loop/FR-2254/S1 several holds are one commit, and so are their lifts", %{dir: dir} do
    root = three(dir)
    before = head(root)

    out =
      loop!(root, ["hold", "a", "b", "c", "--reason", "worked in a lane", "--by", "orchestrator"])

    held = head(root)

    assert git!(root, ["rev-list", "--count", "#{before}..#{held}"]) == "1"

    assert git!(root, ["diff", "--name-only", before, held]) ==
             Enum.map_join(~w(a b c), "\n", &"openspec/changes/#{&1}/.openspec.yaml")

    body = git!(root, ["log", "-1", "--format=%B"])
    assert body =~ "Hold 3 changes"
    for change <- ~w(a b c), do: assert(body =~ "Change: #{change}\n")
    assert body =~ "Hold-Set-By: orchestrator"

    for change <- ~w(a b c) do
      assert Metadata.text(meta_at(root, held, change), "hold") == "worked in a lane"
      assert out =~ "#{change}: held in #{String.slice(held, 0, 12)}: worked in a lane"
    end

    out = loop!(root, ["unhold", "a", "b", "c", "--by", "orchestrator"])
    lifted = head(root)
    assert git!(root, ["rev-list", "--count", "#{held}..#{lifted}"]) == "1"
    assert git!(root, ["log", "-1", "--format=%B"]) =~ "Hold-Lifted-By: orchestrator"
    assert git!(root, ["diff", "--name-only", before, lifted]) == ""
    for change <- ~w(a b c), do: assert(out =~ "#{change}: hold lifted in")

    out = loop!(root, ["hold", "a", "--reason", "one"])
    assert out =~ "a: held in"
    assert git!(root, ["log", "-1", "--format=%s"]) == "Hold a"
  end

  @tag scenario: "coding-loop/FR-2254/S2"
  test "coding-loop/FR-2254/S2 one unknown or unliftable change refuses the whole call",
       %{dir: dir} do
    root = three(dir)
    before = head(root)

    error = refused!(root, ["hold", "a", "nope", "c", "--reason", "x", "--by", "orchestrator"])
    assert error.message =~ "no open change named nope"
    assert head(root) == before
    assert git!(root, ["status", "--porcelain"]) == ""

    error = refused!(root, ["hold", "a", "b", "a", "--reason", "x"])
    assert error.message =~ "a is named twice"
    assert head(root) == before

    loop!(root, ["hold", "a", "--reason", "owner review"])
    loop!(root, ["hold", "b", "--reason", "mine", "--by", "orchestrator"])
    held = head(root)

    error = refused!(root, ["unhold", "b", "a", "--by", "orchestrator"])
    assert error.message =~ "a is held by the person"
    assert head(root) == held
    assert Metadata.text(meta_at(root, held, "b"), "hold") == "mine"
    assert git!(root, ["status", "--porcelain"]) == ""
  end

  @tag scenario: "coding-loop/FR-2254/S3"
  test "coding-loop/FR-2254/S3 several priorities are one commit; one bad value writes none",
       %{dir: dir} do
    root = repo!(dir, %{"a" => planned(), "b" => planned("status: approved\npriority: 4\n")})
    before = git!(root, ["rev-parse", "main"])

    error = refused!(root, ["priority", "a=1", "b=x"])
    assert error.message =~ "not b=x"
    error = refused!(root, ["priority", "a=1", "nope=2"])
    assert error.message =~ "no open change named nope"
    assert git!(root, ["rev-parse", "main"]) == before

    out = loop!(root, ["priority", "a=1", "b=none"])
    after_ = git!(root, ["rev-parse", "main"])
    assert git!(root, ["rev-list", "--count", "#{before}..#{after_}"]) == "1"
    body = git!(root, ["log", "-1", "--format=%B", after_])
    assert body =~ "Set the priority of 2 changes"
    assert body =~ "Change: a\n"
    assert body =~ "Change: b\n"
    assert Metadata.text(meta_at(root, after_, "a"), "priority") == "1"
    assert Metadata.text(meta_at(root, after_, "b"), "priority") == nil
    assert out =~ "a: priority 1 in "
    assert out =~ "b: priority none in "

    out = loop!(root, ["priority", "a", "2"])
    assert out =~ "a: priority 2 in "
    assert git!(root, ["log", "-1", "--format=%s", "main"]) == "Set the priority of a to 2"
  end

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    host = Path.join(dir, "loophost")
    git!(dir, ["clone", "-q", "-o", "server", remote, host])
    git!(host, ["checkout", "-q", "--detach"])
    {remote, host}
  end

  defp claim_ref(remote, change),
    do: git!(Path.dirname(remote), ["--git-dir", remote, "for-each-ref", "refs/claims/#{change}"])

  defp plant!(dir, remote, change, branch, host) do
    time = DateTime.to_iso8601(DateTime.utc_now())
    file = Path.join(dir, "blob-#{change}")
    File.write!(file, Enum.join([branch, host, "", time, "n#{change}"], "\n") <> "\n")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
  end

  @tag scenario: "coding-loop/FR-2255/S1"
  test "coding-loop/FR-2255/S1 several claims and releases in one call", %{dir: dir} do
    root = three(dir)
    {remote, host} = shared!(dir, root)

    out = loop!(host, ["claim", "--branch", "lane/x", "a", "b"])
    assert out =~ "a is claimed by lane/x"
    assert out =~ "b is claimed by lane/x"
    assert claim_ref(remote, "a") != ""
    assert claim_ref(remote, "b") != ""

    out = loop!(host, ["release", "--branch", "lane/x", "a", "b", "c"])
    assert out =~ "dropped the claim on a held by lane/x"
    assert out =~ "dropped the claim on b held by lane/x"
    assert out =~ "c is not claimed"
    assert claim_ref(remote, "a") == ""
    assert claim_ref(remote, "b") == ""
  end

  @tag scenario: "coding-loop/FR-2255/S2"
  test "coding-loop/FR-2255/S2 a change held by another refuses the whole call", %{dir: dir} do
    root = three(dir)
    {remote, host} = shared!(dir, root)
    plant!(dir, remote, "b", "lane/y", "elsewhere-host")

    error = refused!(host, ["claim", "--branch", "lane/x", "a", "b"])
    assert error.message =~ "b is claimed by lane/y on elsewhere-host"
    assert error.message =~ "nothing claimed"
    assert claim_ref(remote, "a") == ""

    loop!(host, ["claim", "--branch", "lane/x", "a"])

    error = refused!(host, ["release", "--branch", "lane/x", "a", "b"])
    assert error.message =~ "b is claimed by lane/y on elsewhere-host, not lane/x"
    assert error.message =~ "nothing dropped"
    assert claim_ref(remote, "a") != ""

    out = loop!(host, ["release", "--force", "a", "b"])
    assert out =~ "dropped the claim on b held by lane/y on elsewhere-host"
    assert claim_ref(remote, "a") == ""
    assert claim_ref(remote, "b") == ""
  end
end
