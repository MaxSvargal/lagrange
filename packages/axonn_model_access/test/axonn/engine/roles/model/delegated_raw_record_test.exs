defmodule Axonn.Engine.Roles.Model.Delegated.RawRecordTest do
  @moduledoc """
  The raw record of a delegated invocation (`agents`: *"Keeping the raw
  undecoded stream is a decision, bounded and swept"*).

  ## ⚠️ Driven through the real port, against a child that is not the agent CLI

  Same seam as `Axonn.Engine.Roles.Model.Delegated.CliTest`: the binary is a
  shell script, and everything above it -- the storage path this file is
  written under, the line framing, the redaction and the sink itself -- is the
  shipping code. That matters more here than anywhere else in this change,
  because the two things being asserted are properties of *where in the byte
  path* the write happens, and a test that fed lines to the sink directly would
  assert neither: it would supply the framing the driver is supposed to do, and
  the credential would never straddle a read.

  NON-VACUITY, per test:

    * a sink written from anywhere at all passes the first test -- so the
      second one splits a credential across two writes from the child, which
      only a sink downstream of `state.buffer` survives, and asserts the value
      is absent rather than merely that a marker is present;
    * a driver that ignored the switch passes the redaction test too -- so the
      first test asserts the file does not exist with the switch off;
    * a sink that propagated its failures still passes both -- so the third
      test makes the file unopenable and asserts the invocation's own result is
      unchanged.
  """
  # keep:needs-lib-seam -- swaps (dynamic:key)
  # Sync: app_env -- `put_config/2` swaps the storage root and the CLI command, which are global.
  use ExUnit.Case, async: false
  import Axonn.ModelAccess.TestSupport.Config, only: [put_config: 2]
  # guards: agents-transcript requirement: the raw stream is kept by decision, bounded and swept

  import ExUnit.CaptureLog

  alias Axonn.ModelAccess.Cli
  alias Axonn.Engine.Roles.Model.Delegated.RawStream
  alias Axonn.ModelAccess.Backend.DelegatedCli
  alias Axonn.Storage.Filesystem

  @deadline 20_000

  @stage "0199aaaa-0000-7000-8000-000000000001"

  @result ~s({"type":"result","subtype":"success","result":"ok",) <>
            ~s("usage":{"input_tokens":11,"output_tokens":3},"total_cost_usd":0.01,) <>
            ~s("session_id":"s-1","uuid":"u-1"})

  # ⚠️ Well over `@min_redactable_bytes`. A shorter sentinel would be dropped by the redaction floor for the
  # reason that floor exists, and the test would then be asserting the floor
  # rather than the sink.
  @secret "oauth-raw-record-sentinel-012345678901"

  setup do
    root =
      Path.join([
        System.tmp_dir!(),
        "delegated-raw-record",
        "root-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)

    put_config(Filesystem, root: root)

    n = System.unique_integer([:positive])

    attribution = %{
      tenant_ref: "tenant-#{n}",
      run_ref: "run-#{n}",
      environment_ref: "env-#{n}",
      interaction_ref: "stage-#{n}:plan"
    }

    {:ok, root: root, attribution: attribution}
  end

  describe "keeping the raw undecoded stream is a decision" do
    @tag subject: "Axonn.ModelAccess.Backend/run-did-not-ask-one"
    test "a run that did not ask for one leaves no file behind", ctx do
      fake_cli!(two_event_script())

      assert {:ok, %{text: "ok"}} = invoke(ctx)

      # ⚠️ Absent, not empty. An opened-and-unwritten file is a run whose
      # conversation was going to be kept and happened to say nothing, which is
      # not the same decision at all.
      refute File.exists?(raw_path(ctx))
    end

    @tag subject: "Axonn.ModelAccess.Backend/run-asked-one-keeps-every"
    test "a run that asked for one keeps every line the child wrote", ctx do
      fake_cli!(two_event_script())

      assert {:ok, %{text: "ok"}} = invoke(ctx, capture_raw_stream?: true)

      lines = raw_lines(ctx)

      # One line per envelope, in arrival order, still undecoded.
      assert length(lines) == 3
      assert Enum.at(lines, 0) =~ ~s("type":"system")
      assert Enum.at(lines, 1) =~ ~s("type":"assistant")
      assert Enum.at(lines, 2) =~ ~s("type":"result")

      assert Enum.all?(lines, &match?({:ok, _}, Jason.decode(&1)))
    end

    @tag subject: "Axonn.ModelAccess.Backend/record-sits-under-run-s"
    test "the record sits under the run's own path, not a caller's", ctx do
      fake_cli!(two_event_script())

      assert {:ok, _} = invoke(ctx, capture_raw_stream?: true)

      {:ok, run_path} = Filesystem.run_path(ctx.attribution)

      assert raw_path(ctx) == Path.join([run_path, "streams", @stage, "plan-1.ndjson"])
      assert String.starts_with?(raw_path(ctx), ctx.root)
    end
  end

  describe "redaction sees whole lines (D6)" do
    @tag subject: "Axonn.ModelAccess.Backend/credential-split-across-two-reads"
    test "a credential split across two reads from the port never reaches the file", ctx do
      # ⚠️ The child writes the line in two halves with a pause between them,
      # so the port delivers the credential in two chunks with the split inside
      # the value. A sink that wrote each chunk as it arrived would match
      # neither half against the secret and would put the whole key on disk in
      # two pieces.
      fake_cli!(split_credential_script())

      assert {:ok, _} =
               invoke(ctx, capture_raw_stream?: true, env: [{"CLAUDE_CODE_OAUTH_TOKEN", @secret}])

      raw = File.read!(raw_path(ctx))

      refute raw =~ @secret
      assert raw =~ "[REDACTED]"

      # ⚠️ And no fragment of it either -- the halves are what a chunk-level
      # sink would have written, so their absence is the assertion that the
      # line was reassembled before it was redacted.
      refute raw =~ String.slice(@secret, 0, 20)
      refute raw =~ String.slice(@secret, 20, 20)

      # The line is still one whole line, still decodable: redaction replaced a
      # value inside it rather than cutting the envelope.
      assert [line] = Enum.filter(raw_lines(ctx), &(&1 =~ "[REDACTED]"))
      assert {:ok, %{"type" => "assistant"}} = Jason.decode(line)
    end
  end

  describe "the record cannot cost the run" do
    @tag subject: "Axonn.ModelAccess.Backend/sink-cannot-opened-logged-invocation"
    test "a sink that cannot be opened is logged and the invocation is unaffected", ctx do
      fake_cli!(two_event_script())

      # ⚠️ A directory where the file goes. `File.open/2` answers `:eisdir`,
      # which is a write failure the platform can actually meet -- a path taken
      # over by something else, a full or read-only volume -- and it is met
      # before a single line has been framed.
      {:ok, run_path} = Filesystem.run_path(ctx.attribution)
      File.mkdir_p!(Path.join(run_path, "streams"))
      File.write!(Path.join([run_path, "streams", @stage]), "")

      log =
        capture_log(fn ->
          assert {:ok, %{text: "ok", events: events}} = invoke(ctx, capture_raw_stream?: true)
          assert length(events) == 3
        end)

      assert log =~ "could not be opened"
      assert File.regular?(Path.join([run_path, "streams", @stage]))
    end
  end

  # --- the child -------------------------------------------------------------

  defp two_event_script do
    """
    printf '%s\\n' '{"type":"system","subtype":"init","version":"2.1.219","session_id":"s-1"}'
    printf '%s\\n' '{"type":"assistant","message":{"content":[{"type":"text","text":"hi"}]}}'
    printf '%s\\n' '#{@result}'
    """
  end

  # ⚠️ The value is read from the child's own env rather than written
  # into the script, so the credential is nowhere on disk but the file this test
  # is about. The `sleep` is what forces two reads: without it the shell's two
  # writes can coalesce into one chunk and the test passes vacuously.
  defp split_credential_script do
    """
    printf '%s\\n' '{"type":"system","subtype":"init","version":"2.1.219","session_id":"s-1"}'
    printf '{"type":"assistant","message":{"content":[{"type":"text","text":"key %s' "$(printf %s "$CLAUDE_CODE_OAUTH_TOKEN" | cut -c1-18)"
    sleep 0.3
    printf '%s"}]}}\\n' "$(printf %s "$CLAUDE_CODE_OAUTH_TOKEN" | cut -c19-)"
    printf '%s\\n' '#{@result}'
    """
  end

  # --- reading back ----------------------------------------------------------

  defp raw_path(ctx) do
    {:ok, run_path} = Filesystem.run_path(ctx.attribution)
    Path.join([run_path, "streams", @stage, "plan-1.ndjson"])
  end

  defp raw_lines(ctx) do
    ctx
    |> raw_path()
    |> File.read!()
    |> String.split("\n", trim: true)
  end

  # --- the invocation --------------------------------------------------------

  defp invoke(ctx, opts \\ []) do
    opts =
      opts
      |> Keyword.put_new(:deadline_ms, @deadline)
      |> Keyword.put(:raw_sink, RawStream)
      |> Keyword.put(:raw_record, %{stage_id: @stage, call: "plan"})

    Cli.invoke("go", paths(ctx.attribution), opts)
  end

  defp fake_cli!(body) do
    dir =
      Path.join([
        System.tmp_dir!(),
        "delegated-raw-record",
        "cli-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(dir)
    path = Path.join(dir, "fake-cli")
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    on_exit(fn -> File.rm_rf(dir) end)

    put_config(DelegatedCli, command: path)

    path
  end

  defp paths(attribution) do
    {:ok, storage_path} = Filesystem.run_path(attribution)
    {:ok, cwd} = Filesystem.ensure_workspace(attribution)
    %{storage_path: storage_path, cwd: cwd}
  end
end
