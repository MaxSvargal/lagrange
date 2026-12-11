# protects: testing/FR-2078
defmodule Gatehouse.VerdictTest do
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture
  alias Gatehouse.Result
  alias Gatehouse.Step
  alias Gatehouse.Verdict

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @author ["-c", "user.name=t", "-c", "user.email=t@t"]

  setup %{tmp_dir: tmp} do
    mirror = Path.join(tmp, "mirror.git")
    seat = Path.join(tmp, "seat")
    desk = Path.join(tmp, "desk")
    File.mkdir_p!(seat)
    GitFixture.git!(tmp, ["init", "-q", "-b", "main", "--bare", mirror])
    GitFixture.repo!(seat, %{"lib/a.ex" => "a\n"})
    GitFixture.git!(tmp, ["clone", "-q", mirror, desk])
    %{mirror: mirror, seat: seat, desk: desk}
  end

  defp tree(dir, rev \\ "HEAD"),
    do: dir |> GitFixture.git!(["rev-parse", rev <> "^{tree}"]) |> String.trim()

  defp result(name, status),
    do: %Result{step: %Step{name: name, run: nil, fix: nil}, status: status}

  defp verdict(results, tree) do
    Verdict.build(results, tree,
      passed?: &(&1.status in [:ok, :earlier, :unaffected]),
      commit: "c",
      seat: "seat-1"
    )
  end

  @tag scenario: "testing/FR-2078/S1"
  test "a published verdict is read back for its tree after an amend keeps it", ctx do
    t = tree(ctx.seat)
    green = verdict([result("compile", :ok), result("test", :unaffected)], t)
    assert :ok = Verdict.publish(ctx.seat, ctx.mirror, green)

    GitFixture.git!(ctx.seat, @author ++ ["commit", "-q", "--amend", "-m", "merged"])
    assert tree(ctx.seat) == t

    found = Verdict.lookup(ctx.mirror, tree(ctx.seat), ctx.desk)
    assert found["tree"] == t
    assert found["status"] == "ok"
    assert found["seat"] == "seat-1"

    assert Enum.map(found["steps"], &{&1["name"], &1["passed"]}) == [
             {"compile", true},
             {"test", true}
           ]
  end

  @tag scenario: "testing/FR-2078/S2"
  test "another tree reads no verdict", ctx do
    assert :ok =
             Verdict.publish(
               ctx.seat,
               ctx.mirror,
               verdict([result("compile", :ok)], tree(ctx.seat))
             )

    GitFixture.put!(ctx.seat, "lib/a.ex", "b\n")
    GitFixture.commit!(ctx.seat, "other tree")

    assert Verdict.lookup(ctx.mirror, tree(ctx.seat), ctx.desk) == nil
  end

  @tag scenario: "testing/FR-2078/S3"
  test "a red step is published and named", ctx do
    t = tree(ctx.seat)
    red = verdict([result("compile", :ok), result("test", :failed), result("audit", :skipped)], t)
    assert :ok = Verdict.publish(ctx.seat, ctx.mirror, red)

    found = Verdict.lookup(ctx.mirror, t, ctx.desk)
    assert found["status"] == "failed"
    assert Verdict.failed(found) == ["test", "audit"]
  end
end
