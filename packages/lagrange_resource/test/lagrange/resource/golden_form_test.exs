defmodule Lagrange.Resource.GoldenFormTest do
  @moduledoc """
  `verification/FR-1245`: a printed form declared with `golden` is rendered
  from its state, its volatile fields blanked, and compared with the
  committed file; a write re-records it only when the diff touches the form
  or its source.
  """
  # protects: verification/FR-1245
  use ExUnit.Case, async: true

  alias Lagrange.Examples.Golden
  alias Lagrange.Resource.Test.ExamplesProduct
  alias Lagrange.Resource.Verification.Info

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Forms do
    @moduledoc false
    def invoice(invoice), do: print(invoice, Decimal.round(invoice.total, 2))
    def unrounded(invoice), do: print(invoice, invoice.total)

    def stamped(invoice) do
      day = Process.get(:day, "2026-11-25")
      {"Invoice\nPrinted #{day}\nTotal #{Decimal.round(invoice.total, 2)}\n", %{printed_at: day}}
    end

    def silent(_invoice), do: {"Invoice\n", %{}}

    defp print(invoice, total), do: "Invoice\nFor #{invoice.buyer}\nTotal #{total}\n"
  end

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Invoice do
    @moduledoc false
    use Ash.Resource,
      domain: Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource.Verification]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      attribute(:buyer, :string, public?: true)
      attribute(:total, :decimal, public?: true)
    end

    actions do
      defaults([:read])
    end

    verification do
      state(:issued, buyer: "Bean There", total: Decimal.new("10.005"))
      golden(:invoice, render: {Forms, :invoice}, state: :issued)
      golden(:stamped, render: {Forms, :stamped}, state: :issued, volatile: [:printed_at])
      golden(:silent, render: {Forms, :silent}, state: :issued, volatile: [:printed_at])
    end
  end

  defp golden(name), do: Enum.find(Info.goldens(Invoice), &(&1.name == name))

  defp check(golden, dir, opts \\ []) do
    Golden.check!(Invoice, golden, [dir: dir, product: ExamplesProduct] ++ opts)
  end

  defp failure(golden, dir, opts \\ []),
    do: assert_raise(ExUnit.AssertionError, fn -> check(golden, dir, opts) end).message

  defp record(name, dir), do: check(golden(name), dir, write: true, touched: :all)

  @tag scenario: "verification/FR-1245/S1"
  @tag subject: "verification/FR-1245/S1/a-changed-total"
  test "a total that stops rounding fails, printing its line from both files", %{tmp_dir: dir} do
    record(:invoice, dir)
    assert :ok = check(golden(:invoice), dir)

    message = failure(%{golden(:invoice) | render: {Forms, :unrounded}}, dir)
    assert message =~ ":invoice"
    assert message =~ "line 3"
    assert message =~ ~s("Total 10.01")
    assert message =~ ~s("Total 10.005")
  end

  @tag scenario: "verification/FR-1245/S2"
  @tag subject: "verification/FR-1245/S2/a-volatile-field"
  test "renders of two days both equal the golden file", %{tmp_dir: dir} do
    record(:stamped, dir)

    for day <- ["2026-11-25", "2026-12-01"] do
      Process.put(:day, day)
      assert :ok = check(golden(:stamped), dir)
    end

    assert File.read!(Golden.path(Invoice, golden(:stamped), dir)) =~ "Printed <printed_at>"
  end

  @tag subject: "verification/FR-1245/a-volatile-field-the-form-does-not-print"
  test "a volatile field the form does not print fails naming it", %{tmp_dir: dir} do
    assert failure(golden(:silent), dir, write: true, touched: :all) =~ ":printed_at"
  end

  @tag subject: "verification/FR-1245/re-record-only-when-touched"
  test "a write re-records only a form the diff touches, and a missing file fails", %{
    tmp_dir: dir
  } do
    assert failure(golden(:invoice), dir) =~ "no golden file"
    record(:invoice, dir)
    changed = %{golden(:invoice) | render: {Forms, :unrounded}}

    assert failure(changed, dir, write: true, touched: []) =~ "line 3"
    assert :ok = check(changed, dir, write: true, touched: [Invoice])
    assert File.read!(Golden.path(Invoice, changed, dir)) =~ "Total 10.005"
  end

  @tag subject: "verification/FR-1245/a-golden-of-an-unknown-state"
  test "a golden naming a state the resource lacks does not compile" do
    source = """
    defmodule #{inspect(__MODULE__)}.Unknown do
      use Ash.Resource,
        domain: #{inspect(__MODULE__)}.Domain,
        extensions: [Lagrange.Resource.Verification]

      attributes do
        uuid_primary_key(:id)
      end

      verification do
        golden(:form, render: {Forms, :invoice}, state: :missing)
      end
    end
    """

    assert {:error, error} =
             Lagrange.Resource.Test.Compile.compile(source, Module.concat(__MODULE__, "Unknown"))

    assert Exception.message(error) =~ "golden :form names the state :missing"
  end
end
