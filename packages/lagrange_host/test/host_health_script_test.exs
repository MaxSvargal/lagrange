defmodule LagrangeHost.HostHealthScriptTest do
  @moduledoc """
  `priv/bin/host-health.sh` asks the serving slot's node, as the serving account, on the
  slot's own environment (`deployment/FR-223`).
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag subject: "LagrangeHost.Health.command/2"

  @script Path.join(LagrangeHost.priv(), "bin/host-health.sh")

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    deployed = Path.join(dir, "deployed")
    File.mkdir_p!(bin)

    for sha <- ["old", "new"], do: File.mkdir_p!(Path.join(deployed, "#{sha}/bin"))
    File.ln_s!("new", Path.join(deployed, "current"))
    File.ln_s!("old", Path.join(deployed, "slot-a"))
    File.ln_s!("new", Path.join(deployed, "slot-b"))

    stub(bin, "systemctl", "[ \"$3\" = product@a.service ] || [ \"$3\" = product@b.service ]")

    stub(
      bin,
      "lagrange-as",
      ~s(printf '%s\\n' "$RELEASE_NODE $ERL_EPMD_PORT" "$*" > "#{dir}/asked"; cat > "#{dir}/code")
    )

    File.write!(Path.join(dir, "accounts.env"), "LAGRANGE_SERVE_USER=serve\n")

    for slot <- ["a", "b"],
        do:
          File.write!(
            Path.join(dir, "slot-#{slot}.env"),
            "RELEASE_NODE=product_#{slot}@127.0.0.1\nERL_EPMD_PORT=4#{slot}70\n"
          )

    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"LAGRANGE_PRODUCT", "product"},
      {"LAGRANGE_DEPLOYED", deployed},
      {"LAGRANGE_SLOT_ENV", dir},
      {"LAGRANGE_AS_PATH", Path.join(bin, "lagrange-as")},
      {"LAGRANGE_ACCOUNTS_ENV", Path.join(dir, "accounts.env")},
      {"LAGRANGE_ENV_FILE", Path.join(dir, "none.env")}
    ]

    {:ok, env: env, dir: dir, deployed: deployed}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o755)
  end

  defp ask(ctx, argv \\ []),
    do: System.cmd("bash", [@script | argv], env: ctx.env, stderr_to_stdout: true)

  defp asked(ctx),
    do: ctx.dir |> Path.join("asked") |> File.read!() |> String.split("\n", parts: 2)

  test "the slot current names is asked, on its own node and port mapper, as the serving account",
       ctx do
    assert {_, 0} = ask(ctx)

    [node, command] = asked(ctx)
    assert node == "product_b@127.0.0.1 4b70"
    assert command =~ "-n -e serve #{ctx.deployed}/slot-b/bin/product rpc "
  end

  test "each question the script asks is Elixir the release can read, sent on stdin", ctx do
    for list <- [[], ["failed"], ["starting"], ["alerts"], ["published"], ["wakes"]] do
      assert {_, 0} = ask(ctx, list)
      [_node, command] = asked(ctx)
      [_, rpc] = String.split(command, " rpc ", parts: 2)
      assert rpc =~ "IO.read(:stdio, :eof)"
      code = File.read!(Path.join(ctx.dir, "code"))
      refute command =~ code
      assert {:ok, _} = Code.string_to_quoted(code), "#{inspect(list)}: #{code}"
    end
  end

  test "the published list asks nothing of a release without the hosting extension", ctx do
    assert {_, 0} = ask(ctx, ["published"])
    code = File.read!(Path.join(ctx.dir, "code"))
    assert code =~ ~r/\Aif List.keymember\?\(Lagrange.Platform.Application.extensions\(\)/
  end

  test "with no slot serving the current release the script exits 2", ctx do
    File.rm!(Path.join(ctx.deployed, "slot-b"))
    File.ln_s!("old", Path.join(ctx.deployed, "slot-b"))

    assert {out, 2} = ask(ctx)
    assert out =~ "no slot of product serves"
    refute File.exists?(Path.join(ctx.dir, "asked"))
  end

  test "the task runs the script under the build's framework checkout as the product" do
    assert LagrangeHost.Health.command(%{release: "product"}, "failed") == [
             "sudo",
             "-n",
             "env",
             "LAGRANGE_PRODUCT=product",
             "/opt/product/build/deps/lagrange/packages/lagrange_host/priv/bin/host-health.sh",
             "failed"
           ]
  end
end
