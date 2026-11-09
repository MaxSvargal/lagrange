defmodule Lagrange.Hosting.SandboxSettingsTest do
  @moduledoc "The name table carries the sandbox library's settings (`platform/FR-133/S6`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Product.Names
  alias Lagrange.Product.Runtime

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "platform/FR-133/S6"

  defmodule Port do
    @moduledoc false
  end

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_hosting

    identity do
      name("FR-107")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Hosting.Extension,
        options: [product: Lagrange.Hosting.SandboxSettingsTest.Port]
      )

      extension(Lagrange.ModelAccess.Extension)
    end
  end

  setup %{tmp_dir: dir} do
    toolchain = Path.join(dir, "toolchain")
    prewarm = Path.join(dir, "prewarm")
    browser = Path.join(dir, "browser")
    File.mkdir_p!(Path.join(toolchain, ".mix"))
    File.mkdir_p!(Path.join(prewarm, "bin"))
    File.write!(Path.join([prewarm, "bin", "esbuild"]), "")
    File.mkdir_p!(browser)

    socket = Path.join(dir, "gateway.sock")
    {_, 0} = System.cmd("mkfifo", [socket])

    with_env(
      LAGRANGE_SANDBOX_MECHANISMS: "beam",
      LAGRANGE_SANDBOX_GATEWAY_SOCKET: socket,
      LAGRANGE_SANDBOX_TOOLCHAIN: toolchain,
      LAGRANGE_SANDBOX_PREWARM: prewarm,
      LAGRANGE_BROWSER_ROOT: browser,
      LAGRANGE_TENANT_DB_HOST: "/run/tenant-pg",
      SANDBOX_CREDENTIAL_KEY: "the-key"
    )

    %{toolchain: toolchain, prewarm: prewarm, browser: browser, socket: socket}
  end

  test "each setting lands under the library's key with the product writing no line", ctx do
    config = Runtime.config(Product, :dev)

    assert config[:lagrange_hosting][:sandbox_mechanisms] == %{elixir: :beam}
    assert config[:ex_sandbox][:gateway_client] == [socket_path: ctx.socket]

    beam = config[:ex_sandbox][:beam]
    assert beam[:exec_path] == [Path.join(ctx.toolchain, "bin")]

    assert beam[:extra_ro_binds] -- ["/etc/alternatives"] ==
             ["/run/tenant-pg", ctx.toolchain, ctx.prewarm, ctx.browser, "/etc/fonts"]

    assert beam[:exec_env] == [
             {"LANG", "C.UTF-8"},
             {"MIX_HOME", Path.join(ctx.toolchain, ".mix")},
             {"MIX_ESBUILD_PATH", Path.join([ctx.prewarm, "bin", "esbuild"])}
           ]

    assert config[:lagrange_hosting][Lagrange.Hosting.Schema] == [prewarm_dir: ctx.prewarm]
    assert config[:lagrange_browser][LagrangeBrowser.BrowserSandbox] == [host_root: ctx.browser]
    assert config[:ash_sandbox][AshSandbox.EncryptedSecret] == [key: "the-key"]
  end

  test "a gateway socket that is not a socket is left out, and docker registers the container stack",
       ctx do
    with_env(
      LAGRANGE_SANDBOX_GATEWAY_SOCKET: Path.join(ctx.toolchain, ".mix"),
      LAGRANGE_SANDBOX_MECHANISMS: "docker"
    )

    config = Runtime.config(Product, :dev)

    refute Keyword.has_key?(config[:ex_sandbox], :gateway_client)
    assert config[:lagrange_hosting][:sandbox_mechanisms] == %{docker: :docker}
  end

  test "a docker host ignores a live gateway socket", ctx do
    with_env(LAGRANGE_SANDBOX_GATEWAY_SOCKET: ctx.socket, LAGRANGE_SANDBOX_MECHANISMS: "docker")

    config = Runtime.config(Product, :dev)

    refute Keyword.has_key?(config[:ex_sandbox], :gateway_client)
  end

  test "with nothing named the beam mechanism gets no bind and no environment" do
    with_env(
      LAGRANGE_SANDBOX_TOOLCHAIN: nil,
      LAGRANGE_SANDBOX_PREWARM: nil,
      LAGRANGE_BROWSER_ROOT: nil,
      LAGRANGE_TENANT_DB_HOST: nil
    )

    config = Runtime.config(Product, :dev)

    refute Keyword.has_key?(config[:ex_sandbox], :beam)
    assert config[:lagrange_hosting][:sandbox_mechanisms] == %{elixir: :beam}
  end

  test "the credential key is required of a release and the mechanisms are not read under test" do
    variables = Names.variables(Product)

    assert %{required: true} =
             Enum.find(variables, &(&1.variable == "SANDBOX_CREDENTIAL_KEY"))

    refute Keyword.has_key?(
             Runtime.config(Product, :test)[:lagrange_hosting],
             :sandbox_mechanisms
           )
  end
end
