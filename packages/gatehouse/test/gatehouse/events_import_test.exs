defmodule Gatehouse.EventsImportTest do
  use ExUnit.Case, async: true

  # protects: verification/FR-1129, the catch ledger, friction ledger and
  # verdict record are imported once, their figures kept and their text dropped

  import Gatehouse.GitFixture

  alias Gatehouse.Events

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @ledger """
  2026-11-01T10:00:00Z\tprecommit\tformat\tok\t0.4\tabc1234
  2026-11-01T10:00:00Z\tprecommit\tcredo\twarned\t2.1\tabc1234\tlib/secret_module.ex:4 says too complex here
  2026-11-01T10:05:00Z\tprepush\tpackages compile alone\tfailed\t30.0\tdef5678
  """

  @friction "2026-11-05T19:45:34Z\tcommit-msg\tcommit-msg:period\tlane/refusals\t34e4e5cec\tdrop the subject's final period\n"

  @verdict %{
    "at" => "2026-11-05T17:15:27Z",
    "commit" => "539e3fd99f6fbdc48261395539fe6a458684e182",
    "tree" => "f874c287dc287bb863ec5a2b1a03ac74b46a19d1",
    "gate" => "handback",
    "status" => "failed",
    "failed" => [
      %{
        "step" => "packages compile alone",
        "finding" => "lagrange_engine: compile failed at /Users/x/a.ex"
      }
    ]
  }

  setup %{tmp_dir: dir} do
    repo!(dir, %{"a.txt" => "a"})
    shared = Path.dirname(Events.path(dir))
    File.mkdir_p!(shared)
    File.write!(Path.join(shared, "ledger.tsv"), @ledger)
    File.write!(Path.join(shared, "friction.tsv"), @friction)
    File.write!(Path.join(shared, "verdicts.jsonl"), JSON.encode!(@verdict) <> "\n")
    %{root: dir, shared: shared}
  end

  @tag subject: "verification/FR-1129/S1"
  test "an import keeps figures and drops text", %{root: root} do
    assert {:ok, 5} = Events.Import.run(root)

    events = Events.read(root, with_test: true)
    assert length(events) == 5
    assert Enum.all?(events, &(&1["imported"] == true))

    warned = Enum.find(events, &(&1["data"]["status"] == "warned"))
    assert %{"step" => "credo", "seconds" => 2.1, "gate" => "precommit"} = warned["data"]
    assert warned["sha"] == "abc1234"
    assert warned["at"] == "2026-11-01T10:00:00Z"

    assert %{"lane" => "lane/refusals", "sha" => "34e4e5cec", "kind" => "refusal"} =
             Enum.find(events, &(&1["kind"] == "refusal"))

    verdict = Enum.find(events, &(&1["kind"] == "verdict"))
    assert %{"gate" => "handback", "status" => "failed", "failed" => [failed]} = verdict["data"]
    assert %{"step" => "packages_compile_alone", "signature" => <<_::binary-size(12)>>} = failed

    written = File.read!(Events.path(root))

    for text <- ["secret_module", "too complex", "final period", "compile failed", "/Users/"],
        do: refute(written =~ text)
  end

  @tag subject: "verification/FR-1129/S2"
  test "a second import adds nothing", %{root: root, shared: shared} do
    assert {:ok, 5} = Events.Import.run(root)

    File.write!(
      Path.join(shared, "ledger.tsv"),
      "2026-11-02T09:00:00Z\tprecommit\tformat\tok\t0.3\tabc1234\n",
      [:append]
    )

    assert {:ok, 1} = Events.Import.run(root)
    assert {:ok, 0} = Events.Import.run(root)
    assert length(Events.read(root, with_test: true)) == 6

    compacted =
      @ledger |> String.split("\n", trim: true) |> Enum.drop(1) |> Enum.map_join(&(&1 <> "\n"))

    File.write!(
      Path.join(shared, "ledger.tsv"),
      compacted <> "2026-11-02T09:00:00Z\tprecommit\tformat\tok\t0.3\tabc1234\n"
    )

    assert {:ok, 0} = Events.Import.run(root)
  end

  @tag subject: "verification/FR-1129/live-rows"
  test "a ledger row a live gate also wrote as an event is not imported", %{root: root} do
    step = %Gatehouse.Step{name: "lint step", run: fn _ -> :ok end, fix: {:edit, "x"}}
    :ok = Gatehouse.Catches.record(root, "precommit", Gatehouse.Gates.run([step]), env: %{})

    assert {:ok, 5} = Events.Import.run(root)

    lint =
      for %{"data" => %{"step" => "lint_step"}} = event <- Events.read(root, with_test: true),
          do: event

    assert [%{"source" => "precommit"}] = lint
  end
end
