defmodule Gatehouse.GatesBaseRefreshTest do
  @moduledoc "`testing/FR-1316`: a prepush whose base moved while it waited refreshes inside its seats."
  # protects: testing/FR-1316, a moved base is refreshed by the unit's command and proved by a child gate in the parent's seats
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @prelude """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  Gatehouse.Config.put_override(:disk_free_bytes, 1_000_000_000_000)
  Gatehouse.Config.put_override(:disk_floor_env, :unset)
  """

  # The one step writes who it ran as, whether it ran inside a held seat, and
  # the pid the host seat's record names.
  @gate """
  defmodule Gate do
    def steps(_gate) do
      [
        %Gatehouse.Step{
          name: "fake",
          run: fn _ ->
            [host] = Gatehouse.HeavyRun.Records.host_seats()
            holder = Gatehouse.HeavyRun.Records.read(host)["pid"]
            line = "\#{System.pid()} \#{Gatehouse.HeavyRun.inside?()} \#{holder}\\n"
            File.write!("ran", line, [:append])
          end,
          fix: {:edit, "x"}
        }
      ]
    end
  end
  """

  defp git!(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp commit!(dir, name) do
    File.write!(Path.join(dir, name), name)
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", name])
    git!(dir, ["rev-parse", "HEAD"])
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # A bare remote, a checkout `work` whose local `main` is A while its
  # fetched `origin/main` is B, a second clone `other` that moves the remote,
  # and a stub `mix` on PATH that runs the gate in a fresh VM, as the child
  # `mix gatehouse.run prepush` would.
  setup %{tmp_dir: tmp} do
    remote = Path.join(tmp, "remote.git")
    work = Path.join(tmp, "work")
    other = Path.join(tmp, "other")
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)

    git!(tmp, ["init", "-q", "--bare", "-b", "main", remote])
    git!(tmp, ["clone", "-q", remote, work])
    git!(work, ["checkout", "-q", "-B", "main"])
    a = commit!(work, "a")
    git!(work, ["push", "-q", "-u", "origin", "main"])
    File.write!(Path.join(work, ".git/info/exclude"), "*\n")
    git!(tmp, ["clone", "-q", remote, other])
    b = commit!(other, "b")
    git!(other, ["push", "-q", "origin", "main"])
    git!(work, ["fetch", "-q", "origin"])

    child = Path.join(tmp, "child.exs")

    File.write!(child, """
    #{@prelude}
    #{@gate}
    Gatehouse.Config.put_override(:root, #{inspect(work)})
    Gatehouse.Gates.main(:prepush, gates: Gate)
    """)

    stub(bin, "mix", """
    echo "child mix $*"
    exec elixir #{Enum.join(code_path(), " ")} #{child}
    """)

    port = Gatehouse.Ports.free_block(4) + 2
    host = Gatehouse.Ports.free_block(2)

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
      {"GATEHOUSE_HOST_HEAVY_PORT", Integer.to_string(host)},
      {"GATEHOUSE_HOST_HEAVY_RUNS", "1"},
      # A child that waits on the seat its parent holds gives up instead of hanging.
      {"GATEHOUSE_HEAVY_WAIT_MS", "15000"},
      {"XDG_STATE_HOME", tmp},
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HEAVY_RUNS", nil},
      {"GATEHOUSE_BASE", nil},
      {"GATEHOUSE_BASE_REFRESH", nil},
      {"GATEHOUSE_BASE_REFRESHES", nil}
    ]

    on_exit(fn -> File.rm("/tmp/gatehouse-host-heavy-#{host}") end)

    {:ok, work: work, other: other, bin: bin, env: env, a: a, b: b, tmp: tmp}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    path
  end

  # The parent gate, in its own VM: it prints its pid, then runs `mix prepush`.
  defp prepush(ctx, env) do
    script = """
    #{@prelude}
    #{@gate}
    IO.puts("parent pid \#{System.pid()}")
    Gatehouse.Config.put_override(:root, #{inspect(ctx.work)})
    Gatehouse.Gates.main(:prepush, gates: Gate)
    """

    System.cmd("elixir", code_path() ++ ["-e", script],
      cd: ctx.work,
      env: ctx.env ++ env,
      stderr_to_stdout: true
    )
  end

  defp short(sha), do: String.slice(sha, 0, 9)

  defp ran(work) do
    case File.read(Path.join(work, "ran")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  @tag scenario: "testing/FR-1316/S1"
  test "a base that moved during the wait is refreshed and proved by a child in the same seats",
       %{work: work, b: b} = ctx do
    refresh = stub(ctx.bin, "refresh", "git merge -q --ff-only origin/main\n")

    {out, code} = prepush(ctx, [{"GATEHOUSE_BASE_REFRESH", refresh}])

    assert code == 0, out
    assert out =~ "base moved to #{short(b)}: refreshed"
    assert out =~ "base: origin/main at #{short(b)}"
    refute out =~ "refused before its first step"
    assert out =~ "child mix gatehouse.run prepush"
    [_, parent] = Regex.run(~r/parent pid (\d+)/, out)

    # The step ran once, in the child, inside the seat the parent holds, and
    # the one host seat's record named the parent all along.
    assert [line] = ran(work)
    assert [child, "true", ^parent] = String.split(line, " ")
    refute child == parent
  end

  @tag scenario: "testing/FR-1316/S2"
  test "a refresh that fails refuses before any step, naming both commits and its last line",
       %{work: work, a: a, b: b} = ctx do
    refresh =
      stub(ctx.bin, "refresh", "echo merging\necho 'merge conflicts in mix.lock'\nexit 1\n")

    {out, code} = prepush(ctx, [{"GATEHOUSE_BASE_REFRESH", refresh}])

    refute code == 0
    assert out =~ "refused before its first step"
    assert out =~ short(a)
    assert out =~ short(b)
    assert out =~ "merge conflicts in mix.lock"
    refute out =~ "child mix"
    assert ran(work) == []
  end

  @tag scenario: "testing/FR-1316/S3"
  test "without a refresh command a behind base refuses as testing/FR-1234 does",
       %{work: work, a: a, b: b} = ctx do
    {out, code} = prepush(ctx, [])

    refute code == 0
    assert out =~ "prepush refused before its first step: the base is not the mirror's"
    assert out =~ "the local main is at #{short(a)} and origin/main is at #{short(b)}"
    refute out =~ "refreshed"
    assert ran(work) == []
  end

  @tag scenario: "testing/FR-1316/S4"
  test "a main that keeps moving is refreshed twice and refused the third time",
       %{work: work, other: other} = ctx do
    calls = Path.join(ctx.tmp, "refresh.calls")

    # Each refresh catches up, and main moves again on the mirror after it.
    refresh =
      stub(ctx.bin, "refresh", """
      echo x >> #{calls}
      git merge -q --ff-only origin/main || exit 1
      cd #{other} && git -c user.name=t -c user.email=t@t commit -q --allow-empty -m again \
        && git push -q origin main
      """)

    {out, code} = prepush(ctx, [{"GATEHOUSE_BASE_REFRESH", refresh}])

    refute code == 0
    assert calls |> File.read!() |> String.split("\n", trim: true) |> length() == 2
    assert length(Regex.scan(~r/: refreshed/, out)) == 2
    assert out =~ "refused before its first step"
    assert ran(work) == []
  end
end
