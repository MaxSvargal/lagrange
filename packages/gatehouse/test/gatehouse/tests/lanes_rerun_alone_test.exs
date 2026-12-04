defmodule Gatehouse.Tests.LanesRerunAloneTest do
  @moduledoc """
  A rerun alone counts as a pass only when it ran the failed tests by name,
  and one that ran none or others leaves the lane red, naming both sets
  (`testing/FR-1612`, `testing/FR-1613`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1612, a rerun that selects no test never passes a lane as a load flake

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :single
  end

  # A `mix` whose lane run fails each name in `FAILED` at `test/one_test.exs:LINE`,
  # and whose rerun alone prints a `--trace` line for each name in `RAN` and exits 0.
  @mix """
  #!/bin/sh
  case "$1" in compile) exit 0 ;; esac
  case "$*" in
    *location:*)
      echo "$*" >> "$RERUNS"
      echo "Running ExUnit with seed: 1, max_cases: 1"
      printf '%s\\n' "$RAN" | while IFS= read -r name; do
        [ -n "$name" ] && printf '  * %s (0.1ms) [L#%s]\\n' "$name" "$LINE"
      done
      printf '\\n%s tests, 0 failures\\n' "$(printf '%s' "$RAN" | grep -c .)"
      exit 0
      ;;
  esac
  n=0
  printf '%s\\n' "$FAILED" | while IFS= read -r name; do
    n=$((n + 1))
    printf '  %s) %s (One.Test)\\n     test/one_test.exs:%s\\n\\n' "$n" "$name" "$LINE"
  done
  printf '%s tests, %s failures\\n' "$(printf '%s\\n' "$FAILED" | grep -c .)" "$(printf '%s\\n' "$FAILED" | grep -c .)"
  exit 1
  """

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "proj")
    File.mkdir_p!(Path.join(root, "a"))
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @mix)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    Gatehouse.Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    pool = Lanes.slot_pool(units: 2, free: fn -> nil end)
    on_exit(fn -> Process.exit(pool, :kill) end)
    %{root: root, tmp: tmp, bin: bin, pool: pool}
  end

  defp run(%{root: root, pool: pool, tmp: tmp, bin: bin}, line, failed, ran) do
    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"RERUNS", Path.join(tmp, "reruns")},
      {"LINE", "#{line}"},
      {"FAILED", Enum.join(failed, "\n")},
      {"RAN", Enum.join(ran, "\n")}
    ]

    Lanes.run(
      [{"a", "a", ["test/one_test.exs"], env}],
      nil,
      root: root,
      table: Table,
      slots: pool,
      compile: false,
      alone_reruns: 3,
      metered: false
    )
  end

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  @six for n <- 1..6, do: "test case #{n}"

  @tag scenario: "testing/FR-1612/S1"
  test "a rerun that selects nothing does not pass", context do
    assert_raise Mix.Error, fn -> run(context, 4, @six, []) end

    assert File.read!(Path.join(context.tmp, "reruns")) =~ "location:test/one_test.exs:4"
    lines = shell_lines()
    refute Enum.any?(lines, &(&1 =~ "passes alone")), Enum.join(lines, "\n")
  end

  @tag scenario: "testing/FR-1612/S2"
  test "a rerun that ran the named test passes", context do
    assert {:warned, detail} = run(context, 1, ["test t1"], ["test t1"])

    assert detail =~ "passes alone: test/one_test.exs:1 (a)"

    assert "  a: passes alone 3 times, failed under load: test/one_test.exs:1" in shell_lines()
  end

  @tag scenario: "testing/FR-1613/S1"
  test "a lane not rerun is red and its line names both sets", context do
    error = assert_raise Mix.Error, fn -> run(context, 4, @six, ["test other"]) end

    assert error.message =~ "the suite failed in: a", error.message

    assert ("  a: not rerun: test/one_test.exs:4 ran 0 of 6 failed tests " <>
              "(ran: test other; not run: #{Enum.join(@six, ", ")}); the lane stays failed") in shell_lines()

    assert Gatehouse.Events.read(context.root, kind: "flake") == []
  end
end
