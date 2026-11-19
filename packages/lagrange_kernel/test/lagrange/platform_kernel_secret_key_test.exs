defmodule Lagrange.PlatformKernelSecretKeyTest do
  @moduledoc "The kernel's `:secret_key` boot check (`platform/FR-280`)."
  # protects: a production release never starts without a 32-byte platform secret key
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Kernel

  @short Base.encode64(:binary.copy(<<7>>, 16))

  @tag scenario: "platform/FR-280/S1"
  @tag subject: "platform/FR-280/S1/no-key-no-start"
  test "a production boot without the key stops, naming the variable and how to make one" do
    with_config(:lagrange_resource, [{Lagrange.Resource.Secrets, []}])

    error =
      assert_raise ArgumentError, fn ->
        Lagrange.Platform.Application.check!(
          secret_key: fn _declaration -> Kernel.secret_key(:prod) end
        )
      end

    assert error.message =~ "LAGRANGE_SECRET_KEY"
    assert error.message =~ "openssl rand -base64 32"

    assert {:warn, message} = Kernel.secret_key(:dev)
    assert message =~ "LAGRANGE_SECRET_KEY"
  end

  @tag scenario: "platform/FR-280/S2"
  @tag subject: "platform/FR-280/S2/a-short-key-no-start"
  test "a production boot with a 16-byte key stops, naming the variable and the length" do
    with_config(:lagrange_resource, [{Lagrange.Resource.Secrets, key: @short}])

    assert {:error, message} = Kernel.secret_key(:prod)
    assert message =~ "LAGRANGE_SECRET_KEY"
    assert message =~ "32 bytes"
    refute message =~ @short
  end

  @tag subject: "Lagrange.Platform.Kernel/a-bad-previous-key-is-named"
  test "a bad previous key is named by its own variable" do
    good = Base.encode64(:binary.copy(<<9>>, 32))

    with_config(:lagrange_resource, [{Lagrange.Resource.Secrets, key: good, previous_key: @short}])

    assert {:error, message} = Kernel.secret_key(:prod)
    assert message =~ "LAGRANGE_SECRET_PREVIOUS_KEY"
  end

  @tag subject: "Lagrange.Platform.Kernel/declares-the-secret-key-check"
  test "the kernel declares the check, and the suite key passes it" do
    assert check = Kernel.boot_checks()[:secret_key]
    assert check.() == :ok
    assert Kernel.secret_key(:prod) == :ok
  end
end
