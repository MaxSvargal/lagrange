defmodule Lagrange.Platform.VerifyTest do
  @moduledoc "`Lagrange.Platform.verify/0` returns what stops the boot, extension boots included."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  defmodule ColdCache do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def boot, do: {:error, :cold_cache}
  end

  defmodule Raises do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def boot, do: raise(ArgumentError, "the ledger is unreachable")
  end

  setup do
    with_config(:lagrange_kernel, product: Lagrange.Config.get_env(:lagrange_kernel, :product))
  end

  defp installing(extensions) do
    held = Lagrange.Config.get_env(:lagrange_kernel, :lagrange_extensions, [])

    with_config(:lagrange_kernel,
      lagrange_extensions: Keyword.update(held, :always, extensions, &(&1 ++ extensions))
    )
  end

  @tag subject: "Lagrange.Platform.verify/0/an-extension-boot-failure-is-returned"
  test "an extension whose boot fails is in the result, and the others are not" do
    assert Lagrange.Platform.verify() == []

    installing([ColdCache, Raises])
    failures = Lagrange.Platform.verify()

    assert "#{inspect(ColdCache)} boot returned {:error, :cold_cache}" in failures
    assert "#{inspect(Raises)} boot raised: the ledger is unreachable" in failures
    assert length(failures) == 2
  end
end
