defmodule LagrangeHost.GatewayAdoptScriptTest do
  @moduledoc "The gateway step's adoption call, with a stub release command (`deployment/FR-225/S3`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-225/S3"

  @bin Path.expand("../../lagrange_hosting/priv/bin", __DIR__)
  @socket "/run/user/1001/ex-sandbox/gateway.sock"

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    {:ok, dir: dir, bin: bin, host_eval: Path.join(bin, "host-eval")}
  end

  defp stub(path, body) do
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  # The release command: records the Elixir it is handed and answers `reply`.
  defp release(ctx, reply, status \\ 0) do
    stub(ctx.host_eval, """
    #!/bin/sh
    cat >>#{ctx.dir}/evals
    printf '%s\\n' "#{reply}"
    exit #{status}
    """)
  end

  defp adopt(ctx, socket \\ @socket) do
    System.cmd(
      "bash",
      ["-c", ~s(. "$0"; gateway_adopt "$1"), Path.join(@bin, "gateway.sh"), socket],
      env: [{"LAGRANGE_PRODUCT", "product"}, {"LAGRANGE_HOST_EVAL", ctx.host_eval}],
      stderr_to_stdout: true
    )
  end

  defp evals(ctx) do
    case File.read(Path.join(ctx.dir, "evals")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  describe "gateway_adopt" do
    test "hands the release the socket and passes when every sandbox moved", ctx do
      release(ctx, "moved 3 of 3")

      assert {"moved 3 of 3\n", 0} = adopt(ctx)

      assert evals(ctx) == [
               ~s[IO.puts(Lagrange.Hosting.Extension.adopt_gateway("#{@socket}").summary)]
             ]
    end

    test "fails and names the sandbox that did not move", ctx do
      release(ctx, "moved 2 of 3; not moved: abc")

      assert {"moved 2 of 3; not moved: abc\n", 1} = adopt(ctx)
    end

    test "fails when the release does not answer", ctx do
      release(ctx, "host-eval: no slot of product serves", 2)

      assert {out, 1} = adopt(ctx)
      assert out =~ "no slot of product serves"
    end

    test "refuses a path it cannot hand the release as a string, and calls nothing", ctx do
      release(ctx, "moved 0 of 0")

      assert {out, 2} = adopt(ctx, ~s(/run/"x".sock))
      assert out =~ "is not a socket path"
      assert evals(ctx) == []
    end
  end
end
