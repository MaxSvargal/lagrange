defmodule Lagrange.Loop.ClaimsBatchTest do
  # protects: a tick refreshes every due claim by one push, and a claim
  # that moved after the tick read it keeps its new holder's text while the
  # others are refreshed.
  # Not async: it sets trace patterns, which the whole VM shares.
  use ExUnit.Case, async: false

  import Lagrange.Loop.Stand.Fixture

  alias Gatehouse.OpenSpec.IdClaims
  alias Lagrange.Loop.Claims

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])

    # `pre-receive` runs once per push that updates a ref.
    hook!(remote, "pre-receive", "echo push >> \"$GIT_DIR/pushes\"\n")
    {:ok, dir: dir, root: root, remote: remote}
  end

  defp hook!(repo, name, body) do
    path = Path.join([repo, "hooks", name])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp plant!(dir, remote, change, branch, root, minutes_ago, commits \\ []) do
    time = DateTime.utc_now() |> DateTime.add(-minutes_ago, :minute) |> DateTime.to_iso8601()
    file = Path.join(dir, "blob-#{change}")
    lines = [branch, host(), root, time, "n#{change}", ""] ++ commits
    File.write!(file, Enum.join(lines, "\n") <> "\n")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
    sha
  end

  defp host, do: System.cmd("hostname", []) |> elem(0) |> String.trim()

  defp text(remote, change) do
    git!(Path.dirname(remote), ["--git-dir", remote, "cat-file", "-p", "refs/claims/#{change}"])
  end

  defp fresh?(remote, change) do
    {:ok, at, _} =
      remote |> text(change) |> String.split("\n") |> Enum.at(3) |> DateTime.from_iso8601()

    DateTime.diff(DateTime.utc_now(), at) < 60
  end

  defp pushes(remote) do
    case File.read(Path.join(remote, "pushes")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> length()
      _ -> 0
    end
  end

  @tag scenario: "coding-loop/FR-12410/S1"
  test "130 claims of the loop are refreshed by one push", %{dir: dir} = context do
    %{root: root, remote: remote} = context
    changes = for n <- 1..130, do: "c#{n}"
    for c <- changes, do: plant!(dir, remote, c, Claims.loop(root), root, 120)

    assert Claims.tend(root) == []

    assert pushes(remote) == 1
    assert Enum.reject(changes, &fresh?(remote, &1)) == []
    assert Claims.read(root) |> Map.keys() |> Enum.sort() == Enum.sort(changes)
  end

  @tag scenario: "coding-loop/FR-12473/S1"
  test "any number of claims is read by the same number of programs", %{dir: dir} = context do
    %{root: root, remote: remote} = context
    plant!(dir, remote, "c1", "lane/c1", root, 5)
    {%{"c1" => %{branch: "lane/c1"}}, one} = programs(fn -> infos(root) end)

    for n <- 2..40, do: plant!(dir, remote, "c#{n}", "lane/c#{n}", root, 5)
    {claims, many} = programs(fn -> infos(root) end)

    assert Map.new(claims, fn {id, claim} -> {id, claim.branch} end) ==
             Map.new(1..40, &{"c#{&1}", "lane/c#{&1}"})

    assert many == one
  end

  @tag scenario: "coding-loop/FR-344/S5"
  test "a claim of the loop refreshed minutes ago costs no push", %{dir: dir} = context do
    %{root: root, remote: remote} = context
    young = plant!(dir, remote, "young", Claims.loop(root), root, 20)

    assert Claims.tend(root) == []
    assert pushes(remote) == 0

    plant!(dir, remote, "due", Claims.loop(root), root, 40)
    assert Claims.tend(root) == []
    assert pushes(remote) == 1
    assert fresh?(remote, "due")
    assert git!(dir, ["--git-dir", remote, "rev-parse", "refs/claims/young"]) == young
  end

  @tag scenario: "coding-loop/FR-12473/S2"
  test "a claim that is no text of a holder hides no other claim", %{dir: dir} = context do
    %{root: root, remote: remote} = context
    plant!(dir, remote, "a", "lane/a", root, 5)
    plant!(dir, remote, "z", "lane/z", root, 5)
    empty = Path.join(dir, "empty")
    File.write!(empty, "")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", empty])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/m", sha])
    head = git!(root, ["rev-parse", "main"])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/n", head])

    assert %{"a" => %{branch: "lane/a"}, "z" => %{branch: "lane/z"}} = claims = infos(root)
    refute Map.has_key?(claims, "m")
  end

  defp infos(root) do
    {:ok, infos} = IdClaims.infos(root, "server", "refs/claims/")
    infos
  end

  # The programs `fun` starts, in its process and those it starts.
  defp programs(fun) do
    test = self()
    counter = spawn_link(fn -> count(0) end)
    :erlang.trace_pattern({System, :cmd, 3}, true, [])

    task =
      Task.async(fn ->
        receive do: (:go -> fun.())
      end)

    :erlang.trace(task.pid, true, [:call, :set_on_spawn, {:tracer, counter}])
    send(task.pid, :go)
    result = Task.await(task, 60_000)
    ref = :erlang.trace_delivered(:all)
    receive do: ({:trace_delivered, _, ^ref} -> :ok)
    :erlang.trace_pattern({System, :cmd, 3}, false, [])
    send(counter, {:sum, test})
    receive do: ({:programs, n} -> {result, n})
  end

  defp count(n) do
    receive do
      {:trace, _, :call, _} -> count(n + 1)
      {:sum, to} -> send(to, {:programs, n})
    end
  end

  @tag scenario: "coding-loop/FR-12410/S2"
  test "a claim replaced after the tick read it keeps the text of its new holder",
       %{dir: dir} = context do
    %{root: root, remote: remote} = context
    for c <- ["a", "b", "c"], do: plant!(dir, remote, c, Claims.loop(root), root, 120)

    # The push runs this program at the remote, after the tick's read.
    taken = plant!(dir, remote, "spare", "lane/other", "/elsewhere", 1)
    git!(dir, ["--git-dir", remote, "update-ref", "-d", "refs/claims/spare"])
    receive = Path.join(dir, "receive")

    File.write!(receive, """
    #!/bin/sh
    git --git-dir "$1" update-ref refs/claims/b #{taken}
    exec git-receive-pack "$1"
    """)

    File.chmod!(receive, 0o755)
    git!(root, ["config", "remote.server.receivepack", receive])
    assert Claims.tend(root) == []

    assert text(remote, "b") =~ "lane/other"
    assert fresh?(remote, "a")
    assert fresh?(remote, "c")
    assert text(remote, "a") =~ Claims.loop(root)
  end

  @tag scenario: "coding-loop/FR-12410/S3"
  test "a merged and an idle claim are returned and the live one refreshed",
       %{dir: dir} = context do
    %{root: root, remote: remote} = context
    base = git!(root, ["rev-parse", "main"])
    git!(root, ["commit", "-q", "--allow-empty", "-m", "landed"])
    head = git!(root, ["rev-parse", "main"])
    git!(root, ["push", "-q", "server", "main"])
    plant!(dir, remote, "merged", "lane/done", "/elsewhere", 8 * 60, [head, base])
    plant!(dir, remote, "idle", "lane/idle", "/elsewhere", 7 * 60)
    plant!(dir, remote, "live", Claims.loop(root), root, 120)

    assert root |> Claims.tend() |> Enum.map(&{&1.change, &1.reason}) |> Enum.sort() ==
             [{"idle", :idle}, {"merged", :merged}]

    assert fresh?(remote, "live")
    assert Claims.read(root) |> Map.keys() == ["live"]
  end
end
