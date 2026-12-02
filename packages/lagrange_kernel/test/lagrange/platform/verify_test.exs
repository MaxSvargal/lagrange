defmodule Lagrange.Platform.VerifyTest do
  @moduledoc "`Lagrange.Platform.verify/0` returns what stops the boot, extension boots included."
  # Sync: node_global -- the boot's `Declaration.load!/0` writes a persistent term
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Product.Declaration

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
    on_exit(fn -> Declaration.load!() end)
    :ok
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
