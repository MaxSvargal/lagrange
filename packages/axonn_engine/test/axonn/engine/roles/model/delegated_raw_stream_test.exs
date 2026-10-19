defmodule Axonn.Engine.Roles.Model.Delegated.RawStreamTest do
  @moduledoc """
  The raw record of a delegated invocation (`agents`: *"Keeping the raw
  undecoded stream is a decision, bounded and swept"*): a failing sink never
  costs the run.
  """
  use ExUnit.Case, async: true
  # guards: agents-transcript requirement: the raw stream is kept by decision, bounded and swept

  import ExUnit.CaptureLog

  alias Axonn.Engine.Roles.Model.Delegated.RawStream

  setup do
    root =
      Path.join([
        System.tmp_dir!(),
        "delegated-raw-stream",
        "root-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)

    {:ok, root: root}
  end

  describe "the record cannot cost the run" do
    @tag subject:
           "Axonn.Engine.Roles.Model.Delegated.RawStream/write-closed-sink-disables-rather"
    test "a write to a closed sink disables it rather than raising", ctx do
      path = Path.join(ctx.root, "closed.ndjson")
      device = RawStream.open(ctx.root, true)

      :ok = RawStream.close(device)

      log = capture_log(fn -> assert RawStream.write(device, "{}") == nil end)

      assert log =~ "could not be written"
      refute File.exists?(path)
    end
  end
end
