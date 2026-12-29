defmodule Gatehouse.HandbackCheapTest do
  @moduledoc """
  `mix gatehouse.handback --cheap` (`gates/FR-082`): a lane's own hand-back
  merges the remote's base, runs the static steps there and prints every red
  with its fix, with no suite, seed repeat or host. The checks run through a
  seam, so no gate runs here.
  """
  use ExUnit.Case, async: true

  # protects: gates/FR-082, gates/FR-083

  alias Gatehouse.{GitFixture, Handback, Verdicts}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    server = Path.join(dir, "server.git")
    main = Path.join(dir, "main")
    lane = Path.join(dir, "lane")
    File.mkdir_p!(main)
    GitFixture.git!(dir, ["init", "-q", "--bare", "-b", "main", server])

    GitFixture.repo!(main, %{
      ".gitignore" => "_build/\ndeps\n",
      ".gatehouse.exs" => inspect(handback: [host: "dev@host", path: "/srv/prepush"]),
      "lib/a.ex" => "defmodule A, do: nil\n"
    })

    GitFixture.git!(main, ["branch", "-M", "main"])
    GitFixture.git!(main, ["remote", "add", "server", server])
    GitFixture.git!(main, ["push", "-q", "server", "main"])
    GitFixture.git!(main, ["worktree", "add", "-q", "-b", "lane/x", lane])
    commit!(lane, "lib/b.ex")
    {:ok, main: main, lane: lane}
  end

  defp commit!(dir, path) do
    File.write!(
      Path.join(dir, path),
      "defmodule M#{System.unique_integer([:positive])}, do: nil\n"
    )

    GitFixture.git!(dir, ["add", "-A"])
    GitFixture.git!(dir, ["commit", "-qm", path])
    sha(dir)
  end

  defp sha(dir), do: dir |> GitFixture.git!(["rev-parse", "HEAD"]) |> String.trim()

  defp red(step, file, message, fix) do
    JSON.encode!(%{
      step: step,
      status: "failed",
      findings: [%{file: file, message: message, fix: fix}]
    })
  end

  defp cheap(lane, checks) do
    test = self()

    Handback.run(lane,
      cheap: true,
      cmd: fn argv, dir, _env ->
        send(test, {:checks, argv})
        checks.(dir)
      end,
      host_cmd: fn _, _ -> flunk("a cheap hand-back asked the loop host") end,
      repeat: fn _, _, _ -> flunk("a cheap hand-back repeated a suite") end
    )
  end

  @tag scenario: "gates/FR-082/S1"
  test "gates/FR-082/S1 every red is printed with its fix", ctx do
    docs = red("docs.rules", "CLAUDE.md", "names no file", "name a tracked file")
    format = red("format", "lib/b.ex", "is not formatted", "run mix format")

    assert {:error, message} =
             cheap(ctx.lane, fn _ -> {docs <> "\nnoise\n" <> format <> "\n", 1} end)

    assert message =~ "docs.rules: CLAUDE.md: names no file; fix: name a tracked file"
    assert message =~ "format: lib/b.ex: is not formatted; fix: run mix format"
    assert %{"status" => "failed", "failed" => [_, _]} = List.last(Verdicts.all(ctx.lane))
  end

  @tag scenario: "gates/FR-082/S2"
  test "gates/FR-082/S2 a landing the lane never fetched is judged with it", ctx do
    commit!(ctx.main, "lib/other_lane.ex")
    GitFixture.git!(ctx.main, ["push", "-q", "server", "main"])
    tip = sha(ctx.main)
    GitFixture.git!(ctx.main, ["update-ref", "-d", "refs/remotes/server/main"])

    checks = fn dir ->
      both? = Enum.all?(~w(b other_lane), &File.exists?(Path.join(dir, "lib/#{&1}.ex")))
      if both?, do: {red("compile", "lib/b.ex", "clash", "rename it"), 1}, else: {"", 0}
    end

    assert {:error, message} = cheap(ctx.lane, checks)
    assert message =~ "compile: lib/b.ex: clash; fix: rename it"
    assert %{"base" => ^tip} = List.last(Verdicts.all(ctx.lane))
  end

  @tag scenario: "gates/FR-082/S3"
  test "gates/FR-082/S3 a green run starts the static steps alone and is recorded", ctx do
    assert {:ok, verdict} = cheap(ctx.lane, fn _ -> {"", 0} end)

    assert_received {:checks, ["mix", "gatehouse.static" | _]}
    refute_received {:checks, _}
    assert %{"status" => "ok"} = Verdicts.fetch(ctx.lane, verdict["tree"], "handback-cheap")
    assert verdict["commit"] == sha(ctx.lane)
    assert verdict["base"] == sha(ctx.main)
  end

  test "a remote that does not answer is no base to pass on", ctx do
    GitFixture.git!(ctx.main, ["remote", "set-url", "server", Path.join(ctx.tmp_dir, "gone.git")])
    assert {:error, message} = cheap(ctx.lane, fn _ -> {"", 0} end)
    assert message =~ "fix: git fetch server main"
    refute_received {:checks, _}
  end
end
