# protects: coding-loop/FR-10398, one log has one owner: the gate's parse, the run
# class, the harness verdict and the train class agree on every stored incident.
# guards: plain ExUnit, because each row is a stored log of a real incident fed to
# every classifier. The 12-04 and 12-05 logs are rebuilt in the lane gate's output
# shape (gate logs are kept from 12-06); the others are cut from the stored logs.
defmodule Lagrange.Loop.VerdictCorpusTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Gate, GateClass, HarnessClass, Verdict}

  @dir Path.expand("../../fixtures/verdict_corpus", __DIR__)
  @timeout "** (ExUnit.TimeoutError) test timed out after 60000ms"
  @assertion "Assertion with == failed"

  @corpus [
    {"1204-hostname.log", 2, :code,
     [%{"file" => "derive_test.exs", "shard" => 1, "message" => @assertion}]},
    {"1205-serial-137.log", 137, :harness, []},
    {"1213-dep-compile.log", 1, :harness, []},
    {"1219-ceiling-137.log", 137, :harness, []},
    {"1219-wall-time.log", 124, :harness, []},
    {"1220-git-shell-128.log", 128, :harness, []},
    {"1222-dep-rebar.log", 1, :harness, []},
    {"1222-lock-mismatch.log", 1, :harness, []}
  ]

  defp owners(log, exit, failures, readings) do
    parsed = Gate.parse(log, exit)
    parsed = if parsed.environment == :seat_output, do: Gate.named(parsed), else: parsed

    class =
      GateClass.of(%{
        exit: exit,
        failing: parsed.failing,
        environment: parsed.environment,
        log: log
      })

    run = %{"exit" => exit, "output" => log, "failures" => failures}

    %{
      gate: if(parsed.environment, do: :harness, else: :code),
      gate_class: if(class.class == "harness", do: :harness, else: :code),
      harness_verdict:
        if(Verdict.harness?(Map.merge(parsed, %{exit: exit, tail: log})),
          do: :harness,
          else: :code
        ),
      harness_class:
        if(elem(HarnessClass.evidence(run, readings), 0) == "harness", do: :harness, else: :code),
      verdict: elem(Verdict.classify(%{exit: exit, log: log, failures: failures}), 0)
    }
  end

  for {file, exit, truth, failures} <- @corpus do
    @tag scenario: "coding-loop/FR-10398/S1"
    test "#{file} is #{truth} for every classifier" do
      log = File.read!(Path.join(@dir, unquote(file)))
      owners = owners(log, unquote(exit), unquote(Macro.escape(failures)), [])
      assert owners == Map.new(owners, fn {k, _} -> {k, unquote(truth)} end)
    end
  end

  @tag scenario: "coding-loop/FR-10398/S2"
  test "a seat whose ssh refused the gate command is the harness's, named seat-refused" do
    log = File.read!(Path.join(@dir, "1220-git-shell-128.log"))
    assert Verdict.classify(%{exit: 128, log: log}) == {:harness, "seat-refused"}
  end

  test "a train red of timeouts under unread memory pressure is harness for every classifier" do
    failures =
      for n <- 0..20,
          do: %{
            "file" => "test/t#{rem(n, 7)}_test.exs",
            "shard" => rem(n, 4),
            "message" => @timeout
          }

    owners = owners("", 2, failures, [%{"at" => "2026-12-19T10:00:00Z", "full_avg60" => nil}])
    assert owners == Map.new(owners, fn {k, _} -> {k, :harness} end)
  end

  @modules ~w(gate gate_class harness_verdict harness_class verdict)

  @tag scenario: "coding-loop/FR-10398/S3"
  test "no verdict module but Verdict defines a classify or a harness?" do
    defined =
      for name <- @modules,
          path = Path.expand("../../../lib/lagrange/loop/#{name}.ex", __DIR__),
          {_, acc} =
            path |> File.read!() |> Code.string_to_quoted!() |> Macro.prewalk([], &defs/2),
          fun <- Enum.uniq(acc),
          do: {name, fun}

    assert Enum.sort(defined) == [{"verdict", :classify}, {"verdict", :harness?}]
  end

  defp defs({def, _, [{:when, _, [{fun, _, _} | _]} | _]} = node, acc)
       when def in [:def, :defp] and fun in [:classify, :harness?],
       do: {node, [fun | acc]}

  defp defs({def, _, [{fun, _, _} | _]} = node, acc)
       when def in [:def, :defp] and fun in [:classify, :harness?],
       do: {node, [fun | acc]}

  defp defs(node, acc), do: {node, acc}
end
