# protects: coding-loop/FR-10244 the watch on a runtime copy switches it to the pinned commit; coding-loop/FR-10245 the running commit is shown beside the pin and a long gap asks the orchestrator; coding-loop/FR-10315 the copy keeps its origin's branches; coding-loop/FR-10316 the running commit is the compiled one and the first copy is made; coding-loop/FR-10317 the drop-in is the own unit's and read back; coding-loop/FR-10319 a failed switch leaves no copy
defmodule Lagrange.Loop.RuntimeTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Build, Inbox, Orchestrator, Pin, Runtime, Status}

  @unit "lagrange-seat-7"

  @show ~S"""
  [ "$2" = show ] || exit 0
  cat "$HOME/.config/systemd/user/$6.d/"*.conf | sed -n 's/^Environment="\(.*\)"$/\1/p' | tr '\n' ' '
  """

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

  # A toolchain whose mix logs its runtime env and arguments, exiting 1 on `fail`, and a systemctl
  # that logs and shows the Environment lines of the unit's drop-ins in their order.
  defp toolchain(dir, fail) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    scripts = [
      {"mix",
       ~s|echo "$LAGRANGE_PATH $MIX_BUILD_ROOT $*" >> #{dir}/mix.calls\n[ "$1" = "#{fail}" ] && exit 1\nexit 0\n|},
      {"elixir", "exit 0\n"},
      {"systemctl", ~s|echo "$*" >> #{dir}/systemctl.calls\n| <> @show}
    ]

    for {name, body} <- scripts do
      path = Path.join(bin, name)
      File.write!(path, "#!/bin/sh\n" <> body)
      File.chmod!(path, 0o755)
    end

    [elixir_lib: Path.join([dir, "lib", "elixir"]), path: bin, unit: @unit]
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
        "home/.config/systemd/user/#{@unit}.service.d/60-product-runtime.conf"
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
  @tag scenario: "coding-loop/FR-10319/S3"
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
             "#{copy} #{build} deps.get\n#{copy} #{build} compile\n" <>
               "#{copy} #{build} lagrange.loop migrate\n"

    assert File.read!(Path.join(dir, "systemctl.calls")) ==
             "--user daemon-reload\n--user show -p Environment --value #{@unit}.service\n"

    assert File.read!(h.dropin) ==
             ~s|[Service]\nNice=5\nEnvironment="LAGRANGE_PATH=#{copy}"\nEnvironment="MIX_BUILD_ROOT=#{build}"\n|

    assert Enum.sort(File.ls!(h.share)) ==
             Enum.sort(["product-aaaaaaaaaa", Path.basename(copy), Path.basename(build)])
  end

  @tag scenario: "coding-loop/FR-10244/S1"
  test "a build root outside the checkout gets dep links that resolve, seeded or kept", %{
    dir: dir
  } do
    {url, _a, b} = lagrange(dir)
    h = host(dir)
    h = %{h | env: Map.delete(h.env, "MIX_BUILD_ROOT")}
    lock(h.root, url, b)
    File.mkdir_p!(Path.join(h.root, "deps/yamerl/include"))
    File.write!(Path.join(h.root, "deps/yamerl/include/yamerl_constr.hrl"), "hrl")
    File.mkdir_p!(Path.join(h.root, "_build/dev/lib/yamerl"))

    File.ln_s!(
      "../../../../deps/yamerl/include",
      Path.join(h.root, "_build/dev/lib/yamerl/include")
    )

    assert :ok = Runtime.switch(h.root, [env: h.env] ++ toolchain(dir, "none"))

    build = Path.join(h.share, "product-" <> String.slice(b, 0, 10) <> ".build")
    include = Path.join(build, "dev/lib/yamerl/include")
    assert File.read!(Path.join(include, "yamerl_constr.hrl")) == "hrl"

    File.rm!(include)
    File.ln_s!("../../../../../loops/product/deps/yamerl/include", include)

    assert :ok = Runtime.switch(h.root, [env: h.env] ++ toolchain(dir, "none"))
    assert File.read!(Path.join(include, "yamerl_constr.hrl")) == "hrl"
  end

  @tag scenario: "coding-loop/FR-10244/S2"
  @tag scenario: "coding-loop/FR-10319/S2"
  test "a failed compile leaves the unit as it was", %{dir: dir} do
    {url, _a, b} = lagrange(dir)
    h = host(dir)
    lock(h.root, url, b)
    before = File.read!(h.dropin)

    assert {:error, reason} = Runtime.switch(h.root, [env: h.env] ++ toolchain(dir, "compile"))
    assert reason =~ "compile exited 1"
    assert File.read!(h.dropin) == before
    refute File.exists?(Path.join(dir, "systemctl.calls"))
    assert File.ls!(h.share) == ["product-aaaaaaaaaa"]
  end

  @tag scenario: "coding-loop/FR-10319/S4"
  test "a switch keeps the older copy a live process runs from, until it ends", %{dir: dir} do
    {url, _a, b} = lagrange(dir)
    h = host(dir)
    lock(h.root, url, b)
    older = ["product-1111111111", "product-1111111111.build"]
    marks = Path.join([h.share, hd(older), ".git"])
    File.mkdir_p!(marks)

    assert :ok =
             Runtime.hold(h.root, %{"LAGRANGE_PATH" => Path.join(h.share, hd(older))})

    assert :ok = Runtime.switch(h.root, [env: h.env] ++ toolchain(dir, "none"))
    assert older -- File.ls!(h.share) == []

    File.rename!(Path.join(marks, "live-#{System.pid()}"), Path.join(marks, "live-99999999"))
    assert :ok = Runtime.switch(h.root, [env: h.env] ++ toolchain(dir, "none"))
    assert older -- File.ls!(h.share) == older
  end

  @tag scenario: "coding-loop/FR-10244/S3"
  @tag scenario: "coding-loop/FR-10316/S1"
  test "the watch runs the commit its code was compiled from, not the lock's", %{dir: dir} do
    {url, _a, b} = lagrange(dir)
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    lock(root, url, b)

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PATH" => Path.join(dir, "live3bd")})

    assert Build.commit() == git!(Path.dirname(__ENV__.file), ["rev-parse", "HEAD"])
    assert Pin.running(root, []) == Build.commit()
    assert Runtime.copy(root, %{"LAGRANGE_PATH" => Path.join(dir, "lagrange")}) == nil
  end

  @tag scenario: "coding-loop/FR-10316/S2"
  @tag scenario: "coding-loop/FR-10315/S1"
  @tag scenario: "coding-loop/FR-10317/S1"
  test "a declared unit with no copy gets its first one, whose refs the upgrade can fetch", %{
    dir: dir
  } do
    {url, _a, b} = lagrange(dir)
    work = String.replace_prefix(url, "file://", "")
    root = Path.join(dir, "product")
    home = Path.join(dir, "home")
    File.mkdir_p!(Path.join(root, "_build"))
    lock(root, url, b)
    env = %{"HOME" => home}
    tools = toolchain(dir, "none")
    dropin = Path.join(home, ".config/systemd/user/#{@unit}.service.d/60-product-runtime.conf")

    refute Runtime.runs_copy?(root, [env: env] ++ tools)
    File.mkdir_p!(Path.dirname(dropin))
    File.write!(dropin, "[Service]\n")
    assert Runtime.runs_copy?(root, [env: env] ++ tools)

    assert :ok = Runtime.switch(root, [env: env] ++ tools)

    copy = Path.join(home, ".local/share/lagrange/product-" <> String.slice(b, 0, 10))
    assert Runtime.commit(copy) == b
    assert File.read!(dropin) =~ ~s|Environment="LAGRANGE_PATH=#{copy}"|

    File.write!(Path.join(work, "README.md"), "c")
    git!(work, ~w(-c user.name=t -c user.email=t@example.com commit -qam c))
    git!(work, ~w(tag stable-2026-12-20))

    # The checks mix lagrange.upgrade makes of its framework checkout, LAGRANGE_PATH.
    assert {_, 0} = System.cmd("git", ~w(-C #{copy} fetch --quiet origin), stderr_to_stdout: true)
    assert git!(copy, ~w(cat-file -t stable-2026-12-20^{commit})) == "commit"

    assert git!(copy, ~w(for-each-ref --contains stable-2026-12-20 refs/heads)) =~
             "refs/heads/main"
  end

  @tag scenario: "coding-loop/FR-10317/S2"
  test "a later drop-in that overrides the copy puts the runtime drop-in back", %{dir: dir} do
    {url, _a, b} = lagrange(dir)
    h = host(dir)
    lock(h.root, url, b)
    before = File.read!(h.dropin)

    File.write!(
      Path.join(Path.dirname(h.dropin), "99-hand.conf"),
      ~s|[Service]\nEnvironment="LAGRANGE_PATH=/elsewhere"\n|
    )

    assert {:error, reason} = Runtime.switch(h.root, [env: h.env] ++ toolchain(dir, "none"))
    assert reason =~ "LAGRANGE_PATH=/elsewhere"
    assert File.read!(h.dropin) == before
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
