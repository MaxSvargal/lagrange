defmodule Lagrange.ModelAccess.Cli.FallbackTest do
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  require Ash.Query

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Metering.ConsumptionRecord
  alias Lagrange.ModelAccess.Backend
  alias Lagrange.ModelAccess.Backend.Availability
  alias Lagrange.ModelAccess.Cli
  alias Lagrange.ModelAccess.Cli.Codex
  alias Lagrange.ModelAccess.Cli.Fallback
  alias Lagrange.ModelAccess.Cli.Invoke

  @moduletag :capture_log
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("../../../fixtures/codex_cli/0.172.0", __DIR__)
  @codex [provider: :openai, model: "gpt-6-sol", effort: "medium"]
  @claude [provider: :anthropic, model: "claude-sonnet-5-5", effort: "high"]

  defmodule Kinds do
    @moduledoc false
    @behaviour Lagrange.ModelAccess.Cli.Driver

    @impl true
    def invoke(prompt, _paths, opts) do
      kind = Keyword.get(opts, :kind, :claude_cli)
      send(self(), {:launched, kind, prompt, opts})

      case Map.fetch!(Process.get(:answers), kind) do
        [answer | rest] ->
          Process.put(:answers, Map.put(Process.get(:answers), kind, rest))
          answer

        answer ->
          answer
      end
    end

    @impl true
    def availability, do: Backend.available(__MODULE__)

    @impl true
    def availability(kind) do
      case Map.get(Process.get(:unavailable, %{}), kind) do
        nil -> Backend.available(__MODULE__)
        reason -> Backend.unavailable(__MODULE__, reason, "#{kind} cannot authenticate")
      end
    end

    @impl true
    def pre_launch_refusal?({:unavailable, _availability}), do: true
    def pre_launch_refusal?(_reason), do: false
  end

  setup do
    for kind <- [:claude_cli, :codex_cli], do: :persistent_term.erase({Fallback, kind})
    :ok
  end

  defp codex_events(lines) do
    {events, _reader} =
      Enum.flat_map_reduce(lines, Codex.reader(model: "gpt-6-sol"), fn line, reader ->
        Codex.read(Jason.decode!(line), reader)
      end)

    Enum.map(events, &Wire.event/1)
  end

  defp codex_turn do
    events =
      @fixtures
      |> Path.join("full_turn.jsonl")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> codex_events()

    {:ok, %{text: "DONE", events: events}}
  end

  defp codex_rate_limited_after_two_tools do
    lines =
      @fixtures |> Path.join("full_turn.jsonl") |> File.read!() |> String.split("\n", trim: true)

    failed =
      Jason.encode!(%{
        "type" => "turn.failed",
        "error" => %{"message" => "exceeded retry limit, last status: 429 Too Many Requests"}
      })

    events = codex_events(Enum.take(lines, 6) ++ [failed])
    {:ok, %{text: "exceeded retry limit", events: events}}
  end

  defp claude_turn(text) do
    init = %{
      "type" => "system",
      "subtype" => "init",
      "apiKeySource" => "none",
      "session_id" => "s-ok"
    }

    result = %{
      "type" => "result",
      "subtype" => "success",
      "is_error" => false,
      "result" => text,
      "session_id" => "s-ok",
      "uuid" => "u-#{System.unique_integer([:positive])}",
      "usage" => %{"input_tokens" => 10, "output_tokens" => 2}
    }

    {:ok, %{text: text, events: Enum.map([init, result], &Wire.event/1)}}
  end

  defp claude_spent do
    init = %{
      "type" => "system",
      "subtype" => "init",
      "apiKeySource" => "none",
      "session_id" => "s-spent"
    }

    result = %{
      "type" => "result",
      "subtype" => "success",
      "is_error" => true,
      "result" => "API Error: 403 your usage limit is reached",
      "session_id" => "s-spent",
      "uuid" => "u-#{System.unique_integer([:positive])}"
    }

    {:ok, %{text: result["result"], events: Enum.map([init, result], &Wire.event/1)}}
  end

  defp invoke(primary, fallback, answers, extra \\ []) do
    Process.put(:answers, answers)
    run_ref = "run-#{System.unique_integer([:positive])}"

    opts =
      Keyword.merge(
        primary,
        [fallback: fallback, session_id: "11111111-1111-4111-8111-111111111111"] ++ extra
      )

    opts = if primary[:provider] == :anthropic, do: Keyword.delete(opts, :provider), else: opts

    answer =
      Invoke.invoke_metered(
        Kinds,
        "the prompt",
        %{storage_path: "/tmp/fallback-test", cwd: nil},
        opts,
        %{tenant_ref: "tenant-fallback", run_ref: run_ref}
      )

    Oban.drain_queue(queue: :metering_write)
    {answer, run_ref}
  end

  defp launches do
    Stream.repeatedly(fn ->
      receive do
        {:launched, kind, prompt, opts} -> {kind, prompt, opts}
      after
        0 -> nil
      end
    end)
    |> Enum.take_while(& &1)
  end

  defp rows(run_ref),
    do: ConsumptionRecord |> Ash.Query.filter(run_ref == ^run_ref) |> Ash.read!(authorize?: false)

  describe "model-access/FR-080 a tier's fallback across kinds" do
    @tag scenario: "model-access/FR-080/S1"
    test "Claude signed out, Codex serves without waiting", %{tmp_dir: dir} do
      auth = Path.join(dir, "auth.json")

      File.write!(
        auth,
        Jason.encode!(%{
          "last_refresh" => DateTime.to_iso8601(DateTime.utc_now()),
          "tokens" => %{}
        })
      )

      with_env([{"CODEX_AUTH_FILE", auth}])

      refute Cli.availability(:claude_cli).available?
      assert %Availability{available?: true} = Cli.availability()

      Process.put(:unavailable, %{claude_cli: :unauthenticated})
      ref = :telemetry_test.attach_event_handlers(self(), [[:lagrange, :model_access, :fallback]])

      {answer, _run_ref} = invoke(@claude, @codex, %{codex_cli: codex_turn()})

      assert {:ok,
              %{
                text: "DONE",
                kind_asked: :claude_cli,
                kind_served: :codex_cli,
                fallback_reason: :unauthenticated
              }} =
               answer

      assert [{:codex_cli, "the prompt", _opts}] = launches()

      assert_received {[:lagrange, :model_access, :fallback], ^ref, %{count: 1},
                       %{asked: :claude_cli, served: :codex_cli, reason: :unauthenticated}}
    end

    @tag scenario: "model-access/FR-080/S2"
    test "a spent subscription before the first tool call runs the fallback in a fresh session" do
      {answer, run_ref} =
        invoke(@claude, @codex, %{claude_cli: claude_spent(), codex_cli: codex_turn()})

      assert {:ok, %{text: "DONE", kind_served: :codex_cli, fallback_reason: :quota}} = answer

      assert [{:claude_cli, "the prompt", claude}, {:codex_cli, "the prompt", codex}] = launches()
      refute codex[:session_id] == claude[:session_id]
      assert codex[:model] == "gpt-6-sol"

      assert Enum.any?(rows(run_ref), &(&1.unit == :requests))
    end

    @tag scenario: "model-access/FR-080/S3"
    test "a refusal after work began is the stage's to retry, and the retry runs the fallback" do
      {first, run_ref} =
        invoke(@codex, @claude, %{
          codex_cli: codex_rate_limited_after_two_tools(),
          claude_cli: claude_turn("ok")
        })

      assert {:ok, %{kind_served: :codex_cli, fallback_reason: nil}} = first
      assert [{:codex_cli, _prompt, _opts}] = launches()
      assert Enum.any?(rows(run_ref), &(&1.unit == :requests))

      {retry, _run_ref} = invoke(@codex, @claude, %{claude_cli: claude_turn("ok")})

      assert {:ok,
              %{
                text: "ok",
                kind_asked: :codex_cli,
                kind_served: :claude_cli,
                fallback_reason: :held
              }} =
               retry

      assert [{:claude_cli, _prompt, _opts}] = launches()
    end

    @tag scenario: "model-access/FR-080/S4"
    test "both kinds unavailable: held as today, naming both" do
      with_env([{"CODEX_AUTH_FILE", nil}])

      assert %Availability{available?: false, reason: :unauthenticated, detail: detail} =
               Cli.availability()

      assert detail =~ "claude_cli" and detail =~ "codex_cli"

      Process.put(:unavailable, %{claude_cli: :unauthenticated, codex_cli: :unauthenticated})
      refused = {:error, {:unavailable, Kinds.availability(:claude_cli)}}

      {answer, _run_ref} = invoke(@claude, @codex, %{claude_cli: refused})

      assert {:refused, {:unavailable, %Availability{reason: :unauthenticated}}} = answer
      assert [{:claude_cli, _prompt, _opts}] = launches()
    end

    @tag scenario: "model-access/FR-080/S5"
    test "no fallback named: the spent launch is refused as before, nothing else starts" do
      Process.put(:answers, %{claude_cli: claude_spent()})

      answer =
        Invoke.invoke_metered(
          Kinds,
          "the prompt",
          %{storage_path: "/tmp/fallback-test", cwd: nil},
          Keyword.delete(@claude, :provider),
          %{tenant_ref: "tenant-fallback", run_ref: "run-#{System.unique_integer([:positive])}"}
        )

      assert {:ok, %{events: events} = invocation} = answer
      refute Map.has_key?(invocation, :kind_served)

      assert {{:refused, %Backend.Refusal{reason: :quota}}, _account} =
               Lagrange.ModelAccess.Cli.Events.classify_result(Wire.raw(Wire.result(events)))

      assert [{:claude_cli, _prompt, _opts}] = launches()
    end
  end

  describe "the tier's configured fallback" do
    @tag subject: "Lagrange.ModelAccess.Cli.Args/fallback-read-per-tier"
    test "a tier's fallback is read from Cli.Args configuration" do
      LagrangeTestKit.Config.with_config(:lagrange_model_access, [
        {Lagrange.ModelAccess.Cli.Args, [fallbacks: [balanced: @codex]]}
      ])

      assert Lagrange.ModelAccess.Cli.Args.fallback(:balanced) == @codex
      assert Lagrange.ModelAccess.Cli.Args.fallback(:fast) == nil

      Process.put(:unavailable, %{claude_cli: :unauthenticated})
      Process.put(:answers, %{codex_cli: codex_turn()})

      assert {:ok, %{kind_served: :codex_cli}} =
               Invoke.invoke_metered(
                 Kinds,
                 "p",
                 %{storage_path: "/tmp/fallback-test", cwd: nil},
                 [tier: :balanced, model: "claude-sonnet-5-5"],
                 %{tenant_ref: "tenant-fallback", run_ref: "run-config"}
               )
    end
  end
end
