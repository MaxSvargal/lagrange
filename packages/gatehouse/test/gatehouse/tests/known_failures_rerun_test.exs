defmodule Gatehouse.Tests.KnownFailuresRerunTest do
  @moduledoc "`testing/FR-1509`: a failed test the lane table knows is not rerun alone."
  # protects: testing/FR-1509: a known failure costs no rerun and still fails its lane
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  defmodule Plain do
    def base_lanes, do: []
    def split(_name), do: :single
  end

  defmodule Ledger do
    def base_lanes, do: []
    def split(_name), do: :single

    def known_failures(root),
      do: root |> Path.join("ledger") |> File.read!() |> String.split("\n")
  end

  # A `mix` whose lane run waits for all `LANES` lanes and then fails A and B,
  # and whose every rerun alone is logged, names the tests it ran and passes.
  @mix """
  #!/bin/sh
  case "$*" in
    *location:*)
      echo "$*" >> "$RERUNS"
      case "$*" in *location:test/one_test.exs:3*) printf '  * test group A (0.1ms) [L#3]\\n' ;; esac
      case "$*" in *location:test/one_test.exs:7*) printf '  * test B (0.1ms) [L#7]\\n' ;; esac
      exit 0
      ;;
  esac
  touch "$RERUNS.$LANE"
  i=0; while [ "$(ls "$RERUNS".* | wc -l)" -lt "$LANES" ] && [ $i -lt 600 ]; do sleep 0.1; i=$((i+1)); done
  printf '  1) test group A (One.Test)\\n     test/one_test.exs:3\\n\\n'
  printf '  2) test B (One.Test)\\n     test/one_test.exs:7\\n\\n2 tests, 2 failures\\n'
  exit 1
  """

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "proj")
    for dir <- ~w(one two), do: File.mkdir_p!(Path.join(root, dir))
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @mix)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    File.write!(Path.join(root, "ledger"), "test/one_test.exs: test group A\n")
    Gatehouse.Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    pool = Lanes.slot_pool(units: 2, free: fn -> nil end)
    on_exit(fn -> Process.exit(pool, :kill) end)
    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"RERUNS", Path.join(tmp, "reruns")}]
    %{root: root, pool: pool, lanes: lanes(["one"], env), env: env, tmp_dir: tmp}
  end

  defp lanes(names, env) do
    for name <- names,
        do:
          {name, name, ["test/one_test.exs"],
           [{"LANE", name}, {"LANES", "#{length(names)}"} | env]}
  end

  defp run(%{root: root, pool: pool, lanes: lanes}, table, opts \\ []) do
    Lanes.run(
      lanes,
      nil,
      [root: root, table: table, slots: pool, compile: false, compile_lanes: false] ++
        [alone_reruns: 1] ++ opts
    )
  end

  defp reruns(tmp) do
    case File.read(Path.join(tmp, "reruns")) do
      {:ok, text} ->
        Regex.scan(~r/location:(\S+)/, text, capture: :all_but_first) |> List.flatten()

      {:error, :enoent} ->
        []
    end
  end

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1509/S1"
  test "a listed failure is not rerun and stays failed", %{tmp_dir: tmp} = context do
    error = assert_raise Mix.Error, fn -> run(context, Ledger) end

    assert reruns(tmp) == ["test/one_test.exs:7"]
    assert "  one: known failure, not rerun alone: test/one_test.exs:3" in shell_lines()
    assert error.message =~ "the suite failed in: one"
    assert error.message =~ "known failure: test/one_test.exs:3 (one)"
    refute error.message =~ "fails alone"
    assert Process.get(:gatehouse_step_stats)["fails_alone"] == ["test/one_test.exs:3 (one)"]
  end

  @tag scenario: "testing/FR-1509/S2"
  test "no callback reruns all", %{tmp_dir: tmp} = context do
    assert {:warned, detail} = run(context, Plain)

    assert reruns(tmp) == ["test/one_test.exs:3", "test/one_test.exs:7"]
    assert detail =~ "passes alone: test/one_test.exs:3 (one), test/one_test.exs:7 (one)"
  end

  @tag subject: "testing/FR-1509/S1"
  test "a known failure does not stop another lane's reruns", %{tmp_dir: tmp} = context do
    context = %{context | lanes: lanes(~w(one two), context.env)}

    assert_raise Mix.Error, fn -> run(context, Ledger, keep_going: false) end
    assert reruns(tmp) == ["test/one_test.exs:7", "test/one_test.exs:7"]
  end
end
