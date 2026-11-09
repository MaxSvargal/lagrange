defmodule Lagrange.Engine.Roles.Model.Delegated.RawStreamTest do
  @moduledoc """
  The raw record of a delegated invocation (`agents`: *"Keeping the raw
  undecoded stream is a decision, bounded and swept"*): a failing sink never
  costs the run.
  """
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  # guards: agents-transcript requirement: the raw stream is kept by decision, bounded and swept

  import ExUnit.CaptureLog

  alias Lagrange.Engine.Roles.Model.Delegated.RawStream

  setup %{tmp_dir: root} do
    {:ok, root: root}
  end

  describe "the record cannot cost the run" do
    @tag subject:
           "Lagrange.Engine.Roles.Model.Delegated.RawStream/write-closed-sink-disables-rather"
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
