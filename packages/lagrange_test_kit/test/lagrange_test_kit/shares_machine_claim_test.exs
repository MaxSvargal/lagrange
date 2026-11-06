defmodule LagrangeTestKit.SharesMachineClaimTest do
  @moduledoc "`testing/FR-937`: a machine-wide share refuses a whole claim and names the share."
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Shares

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp declare(head, claim) do
    module = "KitTest.Declared#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{module} do
      #{head}
      @moduletag :tmp_dir
      @moduletag shares: #{inspect(claim)}
    end
    """)
  end

  defp server(root) do
    name = :"machine_claim_#{System.unique_integer([:positive])}"

    start_supervised!(
      {Shares, resources: [scarce: {:machine, 2}, own: 2], machine_root: root, name: name},
      id: name
    )

    name
  end

  describe "testing/FR-937/S1" do
    @describetag scenario: "testing/FR-937/S1"

    for {label, head} <- [
          {"the shares kit", "use ExUnit.Case, register: false\n  use LagrangeTestKit.Shares"},
          {"the data case", "use KitTest.DataCase, register: false"},
          {"the conn case", "use KitTest.ConnCase, register: false"}
        ] do
      test "a declaration under #{label} fails its file, naming the share" do
        assert_raise ArgumentError, ~r/kit_machine/, fn ->
          declare(unquote(head), kit_machine: :exclusive)
        end
      end
    end
  end

  describe "testing/FR-937/S2" do
    @describetag scenario: "testing/FR-937/S2"

    @tag timeout: 5_000
    test "a claim is refused without waiting and takes no unit", %{tmp_dir: root} do
      shares = server(root)
      :ok = Shares.claim(shares, [:scarce])

      assert_raise ArgumentError, ~r/scarce/, fn ->
        Shares.claim(shares, scarce: :exclusive)
      end

      assert Shares.free(shares).scarce == 1
    end
  end

  describe "testing/FR-937/S3" do
    @describetag scenario: "testing/FR-937/S3"

    test "a unit of a machine-wide resource, and a run's own whole resource, compile" do
      head = "use ExUnit.Case, register: false\n  use LagrangeTestKit.Shares"

      assert [{_, _}] = declare(head, [:kit_machine])
      assert [{_, _}] = declare(head, kit_machine: 1)
      assert [{_, _}] = declare(head, kit_port: :exclusive)
    end

    test "both are granted", %{tmp_dir: root} do
      shares = server(root)

      assert :ok = Shares.claim(shares, scarce: 1, own: :exclusive)
      assert Shares.free(shares) == %{scarce: 1, own: 0}
    end
  end
end
