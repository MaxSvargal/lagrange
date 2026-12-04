defmodule LagrangeHost.HostDeployServingTest do
  @moduledoc """
  A deploy merges the commit the host serves when HEAD lacks it (`deployment/FR-1942`),
  publishes what it made live at `refs/deployed/<host>` (`deployment/FR-1943`), and the
  deploy and `host.status` name the live commits trunk lacks (`deployment/FR-1944`), against
  real git repositories and a stubbed host.
  """
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @inventory """
  all:
    hosts:
      box:
        ansible_host: 10.0.0.1
        ansible_user: max
    children:
      platform:
        hosts:
          box:
  """
  @unknown "0123456789abcdef0123456789abcdef01234567"

  # A product checkout with a bare deploy remote `origin` whose main holds the base. Another
  # clone deploys `a`, a hotfix writing `hotfix`, published at `refs/deployed/box`; the
  # checkout's HEAD `b`, writing `trunk`, is on main and lacks `a`.
  defp live(tmp, hotfix \\ "hotfix.txt", trunk \\ "feature.txt") do
    root = Path.join(tmp, "product")
    origin = Path.join(tmp, "origin.git")
    other = Path.join(tmp, "other")

    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "ops/host/deploy.sh", "#!/bin/sh\ngit rev-parse HEAD >> ../pushed\n")
    File.chmod!(Path.join(root, "ops/host/deploy.sh"), 0o755)
    write(root, "shared.txt", "base\n")
    ok(root, ["init", "-q", "-b", "main"])
    identity(root)
    commit(root, "base")
    ok(tmp, ["clone", "-q", "--bare", root, origin])
    ok(root, ["remote", "add", "origin", origin])

    ok(tmp, ["clone", "-q", origin, other])
    identity(other)
    write(other, hotfix, "hotfix\n")
    a = commit(other, "hotfix")
    ok(other, ["push", "-q", "origin", "HEAD:refs/deployed/box"])

    write(root, trunk, "trunk\n")
    b = commit(root, "trunk")
    ok(root, ["push", "-q", "origin", "HEAD:main"])

    %{root: root, origin: origin, a: a, b: b, pushed: Path.join(tmp, "pushed")}
  end

  defp identity(dir) do
    ok(dir, ["config", "user.email", "t@t"])
    ok(dir, ["config", "user.name", "t"])
  end

  defp commit(dir, message) do
    ok(dir, ["add", "-A"])
    ok(dir, ["commit", "-q", "--allow-empty", "-m", message])
    head(dir)
  end

  defp ok(dir, args) do
    {output, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    output
  end

  defp head(dir), do: dir |> ok(["rev-parse", "HEAD"]) |> String.trim()

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp pushed(path) do
    case File.read(path) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  # The host serving `serving`, or nothing when nil.
  defp host(serving) do
    release =
      if serving,
        do: "ok release serving=#{serving} previous=none previous-2=none\n",
        else: "fail release no serving release\n"

    fn _exe, [_target, command], _opts ->
      cond do
        command =~ "journalctl" -> {"", 0}
        command =~ "host-health.sh" -> {~s({"sandboxes":{"failed":0,"stuck":0},"alerts":[]}\n), 0}
        true -> {release, 0}
      end
    end
  end

  defp deploy(root, serving, argv) do
    Mix.Task.reenable("host.deploy")
    deps = [runner: host(serving), state: root, request: fn _ -> :ok end, wait: 0]
    File.cd!(root, fn -> Mix.Tasks.Host.Deploy.run(argv, deps) end)
  end

  defp deployed(root, serving, argv \\ []),
    do: capture_io(fn -> assert :ok = deploy(root, serving, argv) end)

  defp refused(root, serving, argv \\ []),
    do: with_io(fn -> assert_raise Mix.Error, fn -> deploy(root, serving, argv) end end)

  defp parents(root),
    do: root |> ok(["rev-list", "--parents", "-n", "1", "HEAD"]) |> String.split()

  defp remote_ref(root),
    do: root |> ok(["ls-remote", "origin", "refs/deployed/box"]) |> String.split() |> List.first()

  describe "deployment/FR-1942" do
    @tag scenario: "deployment/FR-1942/S1"
    test "a live hotfix HEAD lacks is merged into the deploy, naming its commits",
         %{tmp_dir: tmp} do
      %{root: root, a: a, b: b, pushed: pushed} = live(tmp)

      out = deployed(root, a)

      merge = head(root)
      assert [^merge, ^b, ^a] = parents(root)
      assert out =~ "merged the serving commit #{a} into HEAD: #{String.slice(a, 0, 7)}"
      assert out =~ "hotfix"
      assert out =~ "ok cutover #{merge}"
      assert pushed(pushed) == [merge]
    end

    @tag scenario: "deployment/FR-1942/S1"
    test "--allow-unmerged merges it too, from a HEAD trunk lacks", %{tmp_dir: tmp} do
      %{root: root, a: a, pushed: pushed} = live(tmp)
      write(root, "unmerged.txt", "x\n")
      c = commit(root, "unmerged")

      out = deployed(root, a, ["--allow-unmerged"])

      merge = head(root)
      assert [^merge, ^c, ^a] = parents(root)
      assert out =~ "merged the serving commit #{a}"
      assert pushed(pushed) == [merge]
    end

    @tag scenario: "deployment/FR-1942/S2"
    test "a conflicting merge is aborted and refused before any push, naming the files",
         %{tmp_dir: tmp} do
      %{root: root, a: a, b: b, pushed: pushed} = live(tmp, "shared.txt", "shared.txt")

      {error, _out} = refused(root, a, ["--allow-unmerged"])

      assert error.message =~ "merging the serving commit #{a} into HEAD failed"
      assert error.message =~ "conflicts in shared.txt"
      assert error.message =~ "--replaces #{a}"
      assert head(root) == b
      assert ok(root, ["status", "--porcelain"]) == ""
      assert File.read!(Path.join(root, "shared.txt")) == "trunk\n"
      assert pushed(pushed) == []
    end

    @tag scenario: "deployment/FR-1942/S2"
    test "a serving commit the deploy remote does not hold is refused as unknown",
         %{tmp_dir: tmp} do
      %{root: root, b: b, pushed: pushed} = live(tmp)

      {error, _out} = refused(root, @unknown)

      assert error.message =~ "the serving commit #{@unknown} is unknown"
      assert error.message =~ "refs/deployed/box"
      assert head(root) == b
      assert pushed(pushed) == []
    end

    @tag scenario: "deployment/FR-1942/S3"
    test "a HEAD that contains the serving commit deploys as it is", %{tmp_dir: tmp} do
      %{root: root, a: a, pushed: pushed} = live(tmp)
      ok(root, ["fetch", "-q", "origin", "refs/deployed/box"])
      ok(root, ["merge", "-q", "--no-edit", a])
      ok(root, ["push", "-q", "origin", "HEAD:main"])
      c = head(root)

      out = deployed(root, a)

      refute out =~ "merged the serving commit"
      assert head(root) == c
      assert pushed(pushed) == [c]
    end

    @tag scenario: "deployment/FR-1942/S3"
    test "a host serving nothing is not checked", %{tmp_dir: tmp} do
      %{root: root, b: b, pushed: pushed} = live(tmp)

      {_error, out} = refused(root, nil)

      refute out =~ "merged the serving commit"
      assert out =~ "ok cutover #{b}"
      assert head(root) == b
      assert pushed(pushed) == [b]
    end

    @tag scenario: "deployment/FR-1942/S4"
    test "--replaces naming the serving commit deploys HEAD without it; another sha refuses",
         %{tmp_dir: tmp} do
      %{root: root, a: a, b: b, pushed: pushed} = live(tmp)

      {error, _out} = refused(root, a, ["--replaces", b])
      assert error.message =~ "--replaces #{b} is not the serving commit #{a}"
      assert pushed(pushed) == []

      out = deployed(root, a, ["--replaces", String.slice(a, 0, 12)])

      refute out =~ "merged the serving commit"
      assert head(root) == b
      assert pushed(pushed) == [b]
    end
  end

  describe "deployment/FR-1943" do
    @tag scenario: "deployment/FR-1943/S1"
    test "the deployed commit is published, and a fresh clone fetches it", %{tmp_dir: tmp} do
      %{root: root, origin: origin, a: a} = live(tmp)

      out = deployed(root, a)

      merge = head(root)
      assert remote_ref(root) == merge
      assert out =~ "ok deployed refs/deployed/box on origin names #{merge}"
      refute ok(root, ["branch", "-r", "--contains", merge]) =~ "origin/"

      fresh = Path.join(tmp, "fresh")
      ok(tmp, ["clone", "-q", origin, fresh])
      ok(fresh, ["fetch", "-q", "origin", "refs/deployed/box"])
      assert ok(fresh, ["rev-parse", "FETCH_HEAD"]) =~ merge
    end

    @tag scenario: "deployment/FR-1943/S1"
    test "--replaces replaces the ref with the commit it deploys", %{tmp_dir: tmp} do
      %{root: root, a: a, b: b} = live(tmp)

      deployed(root, a, ["--replaces", a])

      assert remote_ref(root) == b
    end

    @tag scenario: "deployment/FR-1943/S2"
    test "a refused push fails the report naming the ref, and the release stays",
         %{tmp_dir: tmp} do
      %{root: root, origin: origin, a: a, pushed: pushed} = live(tmp)
      hook = Path.join(origin, "hooks/pre-receive")
      File.write!(hook, "#!/bin/sh\necho refused\nexit 1\n")
      File.chmod!(hook, 0o755)

      {error, out} = refused(root, a)

      merge = head(root)
      assert error.mix == 3
      assert out =~ "ok cutover #{merge}"
      assert out =~ "fail deployed pushing refs/deployed/box to origin failed"
      assert out =~ "next: git push --force origin #{merge}:refs/deployed/box"
      assert pushed(pushed) == [merge]
      assert remote_ref(root) == a
    end

    @tag scenario: "deployment/FR-1943/S2"
    test "a checkout whose remotes lack the deploy remote fails the report naming the ref",
         %{tmp_dir: tmp} do
      %{root: root, a: a, pushed: pushed} = live(tmp)
      ok(root, ["fetch", "-q", "origin", "refs/deployed/box"])
      ok(root, ["remote", "rename", "origin", "mirror"])

      {error, out} = refused(root, a)

      merge = head(root)
      assert error.mix == 3
      assert out =~ "ok cutover #{merge}"
      assert out =~ "fail deployed this checkout has no remote origin"
      assert out =~ "refs/deployed/box was not published"
      assert pushed(pushed) == [merge]
    end
  end

  describe "deployment/FR-1944" do
    @tag scenario: "deployment/FR-1944/S1"
    test "a deploy ends naming the live commits main lacks, until main holds them",
         %{tmp_dir: tmp} do
      %{root: root, a: a} = live(tmp)

      out = deployed(root, a)

      last = out |> String.split("\n", trim: true) |> List.last()
      assert last =~ "warn trunk origin/main lacks 2 live commit(s)"
      assert last =~ "#{String.slice(a, 0, 7)} hotfix"
      assert last =~ "merge them into main"

      ok(root, ["push", "-q", "origin", "HEAD:main"])
      out = deployed(root, head(root))
      refute out =~ "warn trunk"
    end

    @tag scenario: "deployment/FR-1944/S1"
    test "host.status reports them as a warn item, until main holds them", %{tmp_dir: tmp} do
      %{root: root, a: a} = live(tmp)
      config = LagrangeHost.load(root)

      items = LagrangeHost.Report.status(config, root, nil, runner: host(a))

      assert %{status: "warn", detail: detail, next: "merge them into main"} =
               Enum.find(items, &(&1.item == "trunk"))

      assert detail =~ "origin/main lacks 1 live commit(s) of #{String.slice(a, 0, 12)}"
      assert detail =~ "#{String.slice(a, 0, 7)} hotfix"

      ok(root, ["fetch", "-q", "origin", "refs/deployed/box"])
      ok(root, ["merge", "-q", "--no-edit", a])
      ok(root, ["push", "-q", "origin", "HEAD:main"])

      items = LagrangeHost.Report.status(config, root, nil, runner: host(a))
      refute Enum.find(items, &(&1.item == "trunk"))
    end

    @tag scenario: "deployment/FR-1944/S1"
    test "a checkout without the deploy remote reports no trunk item", %{tmp_dir: tmp} do
      %{root: root, a: a} = live(tmp)
      ok(root, ["remote", "remove", "origin"])

      items = LagrangeHost.Report.status(LagrangeHost.load(root), root, nil, runner: host(a))

      assert [%{item: "release"}] = items
    end
  end
end
