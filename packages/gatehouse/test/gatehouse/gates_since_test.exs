defmodule Gatehouse.GatesSinceTest do
  @moduledoc "`verification/FR-1180`: a whole gate run since a ref is scoped by the paths changed since it."
  # Sync: it sets the gate root and the heavy-run port.
  use ExUnit.Case, async: false

  alias Gatehouse.{Config, Gates, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  defmodule Gate do
    @moduledoc false
    def steps(_gate), do: [step("whole", []), step("lib", paths: ["lib/**"])]

    defp step(name, opts) do
      struct!(
        Gatehouse.Step,
        [
          name: name,
          run: fn _ ->
            File.write!(Path.join(Gatehouse.Config.root(), "ran"), name <> "\n", [:append])
          end,
          fix: {:edit, "x"}
        ] ++ opts
      )
    end
  end

  setup %{tmp_dir: dir} do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)

    Config.put_override(:heavy_port, port)
    Config.put_override(:disk_floor_env, :unset)
    Config.put_override(:root, dir)
    Config.put_override(:docker_free_bytes, {:ok, 100 * @gib})
    # guards: the prepush read the host's own free space and refused below its floor
    # (exit 75) on a loop host short of space; the fixture names its own free space
    Config.put_override(:disk_free_bytes, 100 * @gib)

    GitFixture.repo!(dir, %{
      "lib/a.ex" => "a\n",
      "notes.md" => "n\n",
      ".gitignore" => "/_build/\n/ran\n"
    })

    base = dir |> GitFixture.git!(~w(rev-parse HEAD)) |> String.trim()

    on_exit(fn ->
      for key <- [:root, :docker_free_bytes, :disk_free_bytes, :heavy_port, :disk_floor_env],
          do: Config.delete_override(key)
    end)

    {:ok, dir: dir, base: base}
  end

  defp prepush(opts), do: Gates.main(:prepush, [gates: Gate], opts)

  defp ran(dir) do
    case File.read(Path.join(dir, "ran")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.sort()
      {:error, _} -> []
    end
  end

  defp change!(dir, rel, text \\ "changed\n") do
    GitFixture.put!(dir, rel, text)
    GitFixture.commit!(dir, "change #{rel}")
  end

  @tag scenario: "verification/FR-1180/S1"
  test "a step whose paths did not change since the ref is unaffected, and no pass is recorded",
       %{dir: dir, base: base} do
    change!(dir, "notes.md")

    prepush(since: base)

    assert ran(dir) == ["whole"]
    assert_received {:mix_shell, :info, ["since " <> _ = line]}
    assert line =~ "1 changed paths"
    refute Gates.passed?(:prepush, "HEAD", dir)
  end

  @tag scenario: "verification/FR-1180/S1"
  test "a step whose paths changed since the ref runs", %{dir: dir, base: base} do
    change!(dir, "lib/a.ex")

    prepush(since: base)

    assert ran(dir) == ["lib", "whole"]
  end

  @tag scenario: "verification/FR-1180/S1"
  test "a branch ref diffs from its own commit, not from an upstream HEAD holds",
       %{dir: dir, base: base} do
    GitFixture.git!(dir, ["branch", "green", base])
    change!(dir, "lib/a.ex")
    GitFixture.git!(dir, ~w(branch --set-upstream-to=main green))

    prepush(since: "green")

    assert ran(dir) == ["lib", "whole"]
  end

  @tag scenario: "verification/FR-1180/S1"
  test "without a ref every step runs and the pass is recorded", %{dir: dir} do
    change!(dir, "notes.md")

    prepush([])

    assert ran(dir) == ["lib", "whole"]
    assert Gates.passed?(:prepush, "HEAD", dir)
  end

  @tag scenario: "verification/FR-1180/S2"
  test "a changed test global or .gatehouse.exs runs every step whole", %{dir: dir, base: base} do
    for global <- ["mix.lock", "config/runtime.exs", ".gatehouse.exs"] do
      File.rm(Path.join(dir, "ran"))
      change!(dir, global, "[]\n")

      prepush(since: base)

      assert ran(dir) == ["lib", "whole"], global
      assert_received {:mix_shell, :info, ["since " <> _ = line]}
      assert line =~ "every step runs whole"
      assert line =~ "changed"
    end

    assert Gates.passed?(:prepush, "HEAD", dir)
  end

  @tag scenario: "verification/FR-1180/S3"
  test "a ref that is no ancestor of HEAD runs every step whole", %{dir: dir, base: base} do
    GitFixture.git!(dir, ~w(checkout -q -b side))
    change!(dir, "notes.md")
    side = dir |> GitFixture.git!(~w(rev-parse HEAD)) |> String.trim()
    GitFixture.git!(dir, ["checkout", "-q", base])
    change!(dir, "other.md")

    prepush(since: side)

    assert ran(dir) == ["lib", "whole"]
    assert_received {:mix_shell, :info, ["since " <> _ = line]}
    assert line =~ "no ancestor of HEAD"
  end

  @tag scenario: "verification/FR-1180/S3"
  test "an unknown ref runs every step whole", %{dir: dir} do
    change!(dir, "notes.md")

    prepush(since: "no-such-ref")

    assert ran(dir) == ["lib", "whole"]
  end
end
