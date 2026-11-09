defmodule Lagrange.MailerBootCheckTest do
  @moduledoc "The kernel's `:mailer` boot check (`platform/FR-226`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Mailer.UnisenderGo
  alias Lagrange.Platform.Kernel

  @tag scenario: "platform/FR-226/S1"
  @tag subject: "platform/FR-226/S1/production-without-a-mail-key"
  test "a production boot with UnisenderGo and no key stops naming the key" do
    with_config(:lagrange_kernel, [
      {Lagrange.Mailer, adapter: UnisenderGo},
      {UnisenderGo.Credential, key: "  "}
    ])

    error =
      assert_raise ArgumentError, fn ->
        Lagrange.Platform.Application.check!(mailer: fn _declaration -> Kernel.mailer(:prod) end)
      end

    assert error.message =~ "UNISENDER_GO_API_KEY"
    assert {:warn, message} = Kernel.mailer(:dev)
    assert message =~ "UNISENDER_GO_API_KEY"
  end

  @tag subject: "Lagrange.Platform.Kernel/mailer-adapter-in-production"
  test "production without an adapter, or with the local one, fails; a keyed adapter passes" do
    with_config(:lagrange_kernel, [{Lagrange.Mailer, adapter: Swoosh.Adapters.Local}])
    assert {:error, "no production mail adapter" <> _rest} = Kernel.mailer(:prod)

    with_config(:lagrange_kernel, [{Lagrange.Mailer, []}])
    assert {:error, _message} = Kernel.mailer(:prod)

    with_config(:lagrange_kernel, [
      {Lagrange.Mailer, adapter: UnisenderGo},
      {UnisenderGo.Credential, key: "k-1"}
    ])

    assert Kernel.mailer(:prod) == :ok
  end

  @tag subject: "Lagrange.Platform.Kernel/declares-the-mailer-check"
  test "the kernel declares the check" do
    assert [mailer: check] = Kernel.boot_checks()
    assert check.() == :ok
  end
end
