# protects: coding-loop/FR-10244 the watch on a runtime copy switches it to the pinned commit; coding-loop/FR-10245 the running commit is shown beside the pin and a long gap asks the orchestrator
defmodule Lagrange.Loop.RuntimeTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "Pin.running reads LAGRANGE_PATH from the process environment"

  alias Lagrange.Loop.{Inbox, Orchestrator, Pin, Runtime, Status}

  defp lagrange(dir) do
    work = Path.join(dir, "lagrange")
    File.mkdir_p!(work)
    git!(work, ~w(init -q -b main))

    for text <- ~w(a b) do
      File.write!(Path.join(work, "README.md"), text)
      git!(work, ~w(add README.md))
      git!(work, ~w(-c user.name=t -c user.email=t@example.com commit -q -m) ++ [text])
    end

    {"file://" <> work, commit(work, "HEAD~1"), commit(work, "HEAD")}
  end

  defp lock(root, url, sha),
    do:
      File.write!(
        Path.join(root, "mix.lock"),
        ~s|%{\n  "lagrange": {:git, "#{url}", "#{sha}", []},\n}\n|
      )

  # A toolchain whose mix logs its runtime env and arguments, exiting 1 on `fail`, and a systemctl that logs.
  defp toolchain(dir, fail) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    scripts = [
      {"mix",
       ~s|echo "$LAGRANGE_PATH $MIX_BUILD_ROOT $*" >> #{dir}/mix.calls\n[ "$1" = "#{fail}" ] && exit 1\nexit 0\n|},
      {"elixir", "exit 0\n"},
      {"systemctl", ~s|echo "$*" >> #{dir}/systemctl.calls\n|}
    ]

    for {name, body} <- scripts do
      path = Path.join(bin, name)
      File.write!(path, "#!/bin/sh\n" <> body)
      File.chmod!(path, 0o755)
    end

    [elixir_lib: Path.join([dir, "lib", "elixir"]), path: bin]
  end

  defp host(dir) do
    root = Path.join(dir, "product")
    share = Path.join(dir, "share")
    running = Path.join(share, "product-aaaaaaaaaa")

    for d <- [root, running, Path.join(share, "product-1111111111.build"), Path.join(dir, "old")],
        do: File.mkdir_p!(d)

    File.mkdir_p!(Path.join(share, "product-1111111111"))
    File.write!(Path.join([dir, "old", "marker"]), "m")

    dropin =
      Path.join(
        dir,
        "home/.config/systemd/user/lagrange-loop-product.service.d/60-product-runtime.conf"
      )

    File.mkdir_p!(Path.dirname(dropin))

    File.write!(
      dropin,
      ~s|[Service]\nEnvironment="LAGRANGE_PATH=#{running}"\nEnvironment="MIX_BUILD_ROOT=old"\nNice=5\n|
    )

    env = %{
      "LAGRANGE_PATH" => running,
      "MIX_BUILD_ROOT" => Path.join(dir, "old"),
      "HOME" => Path.join(dir, "home")
    }

    %{root: root, share: share, running: running, dropin: dropin, env: env}
  end

  @tag scenario: "coding-loop/FR-10244/S1"
  test "a moved pin gets its runtime copy, build root and unit", %{dir: dir} do
    {url, _a, b} = lagrange(dir)
    h = host(dir)
    lock(h.root, url, b)

    assert :ok = Runtime.switch(h.root, [env: h.env] ++ toolchain(dir, "none"))

    copy = Path.join(h.share, "product-" <> String.slice(b, 0, 10))
    build = copy <> ".build"
    assert Runtime.commit(copy) == b
    assert File.read!(Path.join(build, "marker")) == "m"

    assert File.read!(Path.join(dir, "mix.calls")) ==
             "#{copy} #{build} deps.get\n#{copy} #{build} compile\n"

    assert File.read!(Path.join(dir, "systemctl.calls")) == "--user daemon-reload\n"

    assert File.read!(h.dropin) ==
             ~s|[Service]\nNice=5\nEnvironment="LAGRANGE_PATH=#{copy}"\nEnvironment="MIX_BUILD_ROOT=#{build}"\n|

    assert Enum.sort(File.ls!(h.share)) ==
             Enum.sort(["product-aaaaaaaaaa", Path.basename(copy), Path.basename(build)])
  end

  @tag scenario: "coding-loop/FR-10244/S2"
  test "a failed compile leaves the unit as it was", %{dir: dir} do
    {url, _a, b} = lagrange(dir)
    h = host(dir)
    lock(h.root, url, b)
    before = File.read!(h.dropin)

    assert {:error, reason} = Runtime.switch(h.root, [env: h.env] ++ toolchain(dir, "compile"))
    assert reason =~ "compile exited 1"
    assert File.read!(h.dropin) == before
    refute File.exists?(Path.join(dir, "systemctl.calls"))
  end

  @tag scenario: "coding-loop/FR-10244/S3"
  test "the watch on a runtime copy runs the copy's commit, not the lock's", %{dir: dir} do
    {url, a, b} = lagrange(dir)
    copy = Path.join(dir, "share/product-" <> String.slice(a, 0, 10))
    git!(dir, ["clone", "-q", url, copy])
    git!(copy, ["checkout", "-q", "--detach", a])
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    lock(root, url, b)

    old = System.get_env("LAGRANGE_PATH")
    System.put_env("LAGRANGE_PATH", copy)

    on_exit(fn ->
      if old, do: System.put_env("LAGRANGE_PATH", old), else: System.delete_env("LAGRANGE_PATH")
    end)

    assert Pin.running(root, []) == a
    assert Runtime.copy(root) == copy
    assert Runtime.copy(root, %{"LAGRANGE_PATH" => Path.join(dir, "lagrange")}) == nil
  end

  @tag scenario: "coding-loop/FR-10245/S1"
  test "status and the brief show the running commit beside the pin; a long gap asks", %{dir: dir} do
    root = repo!(dir, %{})
    a = String.duplicate("a", 40)
    b = String.duplicate("b", 40)
    lock(root, "file:///lagrange", b)
    git!(root, ["add", "mix.lock"])
    git!(root, ["commit", "-q", "-m", "pin"])
    lag = fn -> Enum.filter(Inbox.items(root), &(&1.key == "runtime-lag")) end

    assert :ok = Runtime.tick(root, "main", pin: a)
    assert Status.report(root) =~ "platform: runs aaaaaaaaaa, pins bbbbbbbbbb, apart since "

    assert Orchestrator.brief(root, base: "main").text =~
             "platform: runs aaaaaaaaaa, pins bbbbbbbbbb"

    assert lag.() == []

    later = DateTime.add(DateTime.utc_now(), 31 * 60)
    assert :ok = Runtime.tick(root, "main", pin: a, now: later)
    assert [item] = lag.()
    assert item.addressee == "orchestrator"
    assert item.reason =~ "runs aaaaaaaaaa, pins bbbbbbbbbb"

    assert :ok = Runtime.tick(root, "main", pin: b, now: later)
    assert lag.() == []
    assert Status.report(root) =~ "platform: runs bbbbbbbbbb, pins bbbbbbbbbb\n"
  end
end
