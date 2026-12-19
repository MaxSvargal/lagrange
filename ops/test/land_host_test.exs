defmodule Ops.LandHostTest do
  @moduledoc """
  `coding-loop/FR-649`: `mix lagrange.land --prepush SHORT` lands a train the
  loop host proved, in one command: it waits on the host run, refuses a red
  run or a moved main, imports the pass in a throwaway worktree into the
  caller's ledger, pushes only the declared refs by leased pushes, and a
  rerun pushes only what lags.
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-649

  alias Gatehouse.Gates
  alias Ops.Land.Host

  @moduletag :tmp_dir

  @publish [{"server", ["main", "green"]}, {"origin", ["main"]}]
  @host %{host: "loop-host", path: "/home/dev1/prepush/product", remote: "server"}

  setup %{tmp_dir: dir} do
    remotes = for name <- ~w(server origin backup), into: %{}, do: {name, bare(dir, name)}
    root = Path.join(dir, "repo")
    git(dir, ["init", "-q", "-b", "main", root])
    identify(root)
    for {name, path} <- remotes, do: git(root, ["remote", "add", name, path])
    put(root, ".gitignore", "_build/\n")
    put(root, "tracked.txt", "clean\n")
    commit(root, "init")
    git(root, ["push", "-q", "server", "main", "main:green"])
    git(root, ["push", "-q", "origin", "main"])
    git(root, ["push", "-q", "backup", "main"])
    base = rev(root, "HEAD")

    # The train, built on the host's clone and pushed to the server only.
    host = Path.join(dir, "host")
    git(dir, ["clone", "-q", "-o", "server", remotes["server"], host])
    identify(host)
    git(host, ["switch", "-q", "-c", "train/t"])
    put(host, "train.txt", "train\n")
    commit(host, "train")
    git(host, ["push", "-q", "server", "train/t"])
    train = rev(host, "HEAD")

    File.write!(Path.join(root, "tracked.txt"), "dirty\n")
    {:ok, agent} = Agent.start_link(fn -> [] end)

    {:ok,
     root: root,
     host: host,
     remotes: remotes,
     base: base,
     train: train,
     agent: agent,
     dir: Path.join(dir, "land-tree")}
  end

  # The host: its wait prints `wait` and exits `status`; its ledger holds
  # `ledger`; a records patch is served when `patch` names one.
  defp host_cmd(ctx, wait, status, opts \\ []) do
    fn "ssh", args ->
      line = List.last(args)
      Agent.update(ctx.agent, &[line | &1])

      cond do
        String.starts_with?(line, "lagrange-prepush --wait ") ->
          {wait, status}

        String.starts_with?(line, "if test -e ") ->
          {if(p = opts[:patch], do: File.read!(p), else: ""), 0}

        String.starts_with?(line, "cat -- ") ->
          {opts[:ledger] || "prepush\t#{ctx.train}\t#{rev(ctx.host, "HEAD^{tree}")}\n", 0}
      end
    end
  end

  defp land(ctx, cmd, extra \\ []) do
    Host.run(
      ctx.root,
      {:prepush, String.slice(ctx.train, 0, 8)},
      Keyword.merge(
        [host: @host, publish: @publish, push: true, dir: ctx.dir, host_cmd: cmd],
        extra
      )
    )
  end

  defp passed(ctx), do: "prepush #{String.slice(ctx.train, 0, 8)} passed; log /logs/run.log\n"

  defp remote_ref(ctx, name, ref) do
    case String.split(git(ctx.root, ["ls-remote", ctx.remotes[name], "refs/heads/" <> ref])) do
      [sha | _] -> sha
      [] -> nil
    end
  end

  defp refs(ctx) do
    for {name, ref} <- [
          {"server", "main"},
          {"server", "green"},
          {"origin", "main"},
          {"backup", "main"}
        ],
        into: %{},
        do: {{name, ref}, remote_ref(ctx, name, ref)}
  end

  describe "coding-loop/FR-649" do
    @tag scenario: "coding-loop/FR-649/S1"
    test "a green train lands on the declared refs, its pass in the caller's ledger", ctx do
      status = git(ctx.root, ["status", "--porcelain"])

      assert {:ok, outcome} = land(ctx, host_cmd(ctx, passed(ctx), 0))

      assert outcome.pushed
      assert outcome.commit == ctx.train
      assert remote_ref(ctx, "server", "main") == ctx.train
      assert remote_ref(ctx, "server", "green") == ctx.train
      assert remote_ref(ctx, "origin", "main") == ctx.train

      assert File.read!(Gates.ledger("prepush", ctx.root)) =~
               "prepush\t#{ctx.train}\t#{rev(ctx.host, "HEAD^{tree}")}\t"

      assert rev(ctx.root, "HEAD") == ctx.base
      assert git(ctx.root, ["symbolic-ref", "--short", "HEAD"]) == "main\n"
      assert git(ctx.root, ["status", "--porcelain"]) == status
      refute File.exists?(ctx.dir)

      assert [_one] =
               Regex.scan(~r/^worktree /m, git(ctx.root, ["worktree", "list", "--porcelain"]))

      assert "lagrange-prepush --wait #{String.slice(ctx.train, 0, 8)}" in Agent.get(
               ctx.agent,
               & &1
             )
    end

    @tag scenario: "coding-loop/FR-649/S1"
    test "a records patch lands as the records commit the host proved", ctx do
      scratch = Path.join(Path.dirname(ctx.root), "records")
      git(Path.dirname(ctx.root), ["clone", "-q", "-o", "server", ctx.remotes["server"], scratch])
      identify(scratch)
      git(scratch, ["checkout", "-q", "--detach", ctx.train])
      put(scratch, "openspec/changes/x/rehearsal.txt", "tree: fresh\n")
      commit(scratch, "records")
      patch = Path.join(Path.dirname(ctx.root), "run.records.patch")
      File.write!(patch, git(scratch, ["diff", "--binary", "HEAD~1", "HEAD"]))
      proved = rev(scratch, "HEAD^{tree}")

      cmd =
        host_cmd(ctx, passed(ctx), 0,
          patch: patch,
          ledger: "prepush\t#{ctx.train}\t#{proved}\n"
        )

      assert {:ok, outcome} = land(ctx, cmd)

      assert outcome.commit != ctx.train
      assert rev(ctx.root, outcome.commit <> "^{tree}") == proved
      assert rev(ctx.root, outcome.commit <> "~1") == ctx.train
      assert remote_ref(ctx, "server", "main") == outcome.commit

      assert File.read!(Gates.ledger("prepush", ctx.root)) =~
               "prepush\t#{outcome.commit}\t#{proved}\t"

      assert "if test -e /logs/run.records.patch; then cat -- /logs/run.records.patch; fi" in Agent.get(
               ctx.agent,
               & &1
             )
    end

    @tag scenario: "coding-loop/FR-649/S2"
    test "a red run pushes nothing", ctx do
      before = refs(ctx)
      wait = "prepush #{String.slice(ctx.train, 0, 8)} failed with 1\n"

      assert {:error, message} = land(ctx, host_cmd(ctx, wait, 1))

      assert message =~ "exited 1"
      assert message =~ "failed with 1"
      assert refs(ctx) == before
      refute File.exists?(Gates.ledger("prepush", ctx.root))
    end

    @tag scenario: "coding-loop/FR-649/S3"
    test "a rerun pushes only the lagging remote, and a third reports already landed", ctx do
      git(ctx.host, ["push", "-q", "server", "HEAD:main", "HEAD:green"])
      cmd = host_cmd(ctx, passed(ctx), 0)

      assert {:ok, second} = land(ctx, cmd)

      assert [
               [
                 "push",
                 "--atomic",
                 "--force-with-lease=refs/heads/main:" <> old,
                 "origin",
                 target
               ]
             ] =
               second.pushes

      assert old == ctx.base
      assert target == "#{ctx.train}:refs/heads/main"
      assert remote_ref(ctx, "origin", "main") == ctx.train
      assert remote_ref(ctx, "server", "main") == ctx.train
      refute File.exists?(Gates.ledger("prepush", ctx.root))

      before = refs(ctx)
      assert {:ok, third} = land(ctx, cmd)
      assert third.pushes == []
      assert Host.format(third) =~ "already landed"
      assert refs(ctx) == before
    end

    @tag scenario: "coding-loop/FR-649/S4"
    test "main moved under the train", ctx do
      git(ctx.root, ["switch", "-q", "-c", "other"])
      put(ctx.root, "other.txt", "other\n")
      commit(ctx.root, "other")
      moved = rev(ctx.root, "HEAD")
      git(ctx.root, ["push", "-q", "server", "other:main"])
      git(ctx.root, ["switch", "-q", "main"])
      before = refs(ctx)

      assert {:error, message} = land(ctx, host_cmd(ctx, passed(ctx), 0))

      assert message =~ moved
      assert message =~ ctx.train
      assert refs(ctx) == before
      refute File.exists?(ctx.dir)
    end

    @tag scenario: "coding-loop/FR-649/S5"
    test "an undeclared remote gets nothing", ctx do
      backup = remote_ref(ctx, "backup", "main")

      assert {:ok, outcome} = land(ctx, host_cmd(ctx, passed(ctx), 0))

      assert remote_ref(ctx, "backup", "main") == backup
      assert outcome.pushes |> Enum.map(&remote_of/1) == ["server", "origin"]
      text = Host.format(%{outcome | pushed: false})
      assert text =~ "git push --atomic"
      refute text =~ "backup"
    end
  end

  test "Gatehouse.Config reads land: [publish:, cadence_hours:]", %{tmp_dir: dir} do
    root = Path.join(dir, "configured")
    File.mkdir_p!(root)

    File.write!(
      Path.join(root, ".gatehouse.exs"),
      inspect(land: [publish: @publish, cadence_hours: 6])
    )

    land = Gatehouse.Config.section(:land, root)
    assert land[:publish] == @publish
    assert land[:cadence_hours] == 6
  end

  test "an undeclared shape of publish: is refused before the host is asked", ctx do
    assert {:error, message} = land(ctx, host_cmd(ctx, passed(ctx), 0), publish: [{"server", []}])
    assert message =~ "land: [publish:]"
    assert Agent.get(ctx.agent, & &1) == []
  end

  # The remote of a push's argv: the word after the leases.
  defp remote_of(["push", "--atomic" | rest]),
    do: rest |> Enum.reject(&String.starts_with?(&1, "--")) |> hd()

  defp bare(dir, name) do
    path = Path.join(dir, name <> ".git")
    git(dir, ["init", "-q", "--bare", "-b", "main", path])
    path
  end

  defp identify(repo) do
    git(repo, ["config", "user.name", "t"])
    git(repo, ["config", "user.email", "t@example.com"])
  end

  defp rev(dir, ref), do: String.trim(git(dir, ["rev-parse", ref]))

  defp put(root, rel, text) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp commit(root, message) do
    git(root, ["add", "-A"])
    git(root, ["commit", "-q", "-m", message])
  end

  defp git(dir, args) do
    {out, 0} =
      System.cmd("git", ["-C", dir | args],
        env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}],
        stderr_to_stdout: true
      )

    out
  end
end
