defmodule Lagrange.Examples.MatrixTest.ClerkCreates do
  @moduledoc "A written example for the `:viewer` `:active` cell of `Note.create`, run as a clerk."
  use Lagrange.Examples,
    for: {Lagrange.Resource.Test.Shop.Note, :create},
    product: Lagrange.Resource.Test.Shop.Product,
    register: false

  example :clerk_creates do
    actor(:clerk)
    input(%{title: "written", tenant_id: {:given, :tenant, :id}})
    outcome(:ok)
  end

  example :other_tenant_refused do
    actor(:other_tenant)
    input(%{title: "written", tenant_id: {:given, :tenant, :id}})
    outcome(:forbidden)
  end
end

defmodule Lagrange.Examples.MatrixTest do
  @moduledoc "`verification/FR-1234`: each action's cells, decided by `Ash.can?` and a real call, pinned in a file."
  use ExUnit.Case, async: true

  alias Lagrange.Examples.Matrix
  alias Lagrange.Examples.MatrixTest.ClerkCreates
  alias Lagrange.Resource.Test.Shop

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp matrix!(dir, rows) do
    path = Path.join(dir, "access.matrix")
    File.write!(path, "# pinned\n" <> Enum.map_join(rows, "", &(Enum.join(&1, "\t") <> "\n")))
    path
  end

  @tag subject: "verification/FR-1234/S1"
  test "a loosened policy fails against the pinned row, naming the row, the file and allow",
       %{tmp_dir: dir} do
    path = matrix!(dir, [[inspect(Shop.Ticket) <> ".close", "viewer", "active", "refuse"]])
    cell = {Shop.Ticket, :close, :viewer, :active}

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Matrix.run(cell, :derived, Shop.Product, Matrix.options(path))
      end

    assert error.message =~ "Lagrange.Resource.Test.Shop.Ticket.close\\tviewer\\tactive"
    assert error.message =~ "#{path}:2 says refuse, the run decided allow"
  end

  @tag scenario: "verification/FR-1234/S1"
  @tag subject: "verification/FR-1234/S1/a-cell-missing-from-the-file"
  test "a cell missing from the file fails naming the file", %{tmp_dir: dir} do
    path = matrix!(dir, [])

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Matrix.run({Shop.Note, :create, :clerk, :active}, :derived, Shop.Product, file: path)
      end

    assert error.message =~ "#{path} has no row; the run decided allow"
  end

  @tag subject: "verification/FR-1234/S2"
  test "a check and a call that disagree fail, naming the cell and both answers" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        Matrix.decide({Shop.Ticket, :stamp, :clerk, :active}, Shop.Product)
      end

    assert error.message =~ "Lagrange.Resource.Test.Shop.Ticket.stamp\\tclerk\\tactive"
    assert error.message =~ "Ash.can? true, the call forbidden"

    assert Matrix.decide({Shop.Ticket, :stamp, :viewer, :active}, Shop.Product) == :refuse
    assert Shop.Ticket |> Ash.read!(authorize?: false) == []
  end

  @tag subject: "verification/FR-1234/a-cell-whose-check-and-call-agree-is-decided"
  test "a cell whose check and call agree is decided" do
    assert Matrix.decide({Shop.Note, :create, :clerk, :active}, Shop.Product) == :allow
    assert Matrix.decide({Shop.Note, :create, :viewer, :active}, Shop.Product) == :refuse

    assert {Shop.Note, :create, :viewer, :suspended} in Matrix.cells(
             {Shop.Note, :create},
             Shop.Product
           )
  end

  @tag subject: "verification/FR-1234/S3"
  test "a create a suspended tenant may run fails against its refuse row", %{tmp_dir: dir} do
    note = inspect(Shop.Note) <> ".create"

    path =
      matrix!(dir, [
        [note, "clerk", "active", "allow"],
        [note, "clerk", "suspended", "refuse"]
      ])

    assert Matrix.run({Shop.Note, :create, :clerk, :active}, :derived, Shop.Product, file: path) ==
             :allow

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Matrix.run({Shop.Note, :create, :clerk, :suspended}, :derived, Shop.Product, file: path)
      end

    assert error.message =~ "#{note}\\tclerk\\tsuspended"
    assert error.message =~ "#{path}:3 says refuse, the run decided allow"
  end

  @tag subject: "verification/FR-1234/S4"
  test "a row that turns from refuse to allow is not written without a change tail",
       %{tmp_dir: dir} do
    key = Enum.join([inspect(Shop.Ticket) <> ".close", "viewer", "active"], "\t")
    new = Enum.join([inspect(Shop.Note) <> ".create", "clerk", "active"], "\t")
    path = matrix!(dir, [[key, "refuse"]])
    before = File.read!(path)

    error =
      assert_raise ArgumentError, fn ->
        Matrix.write(path, %{key => :allow, new => :allow})
      end

    assert error.message =~ "turn from refuse to allow"
    assert error.message =~ "#{path}:2 #{key}"
    assert File.read!(path) == before

    :ok = Matrix.write(path, %{key => :allow, new => :allow}, change: "loosen-tickets")
    rows = Matrix.read(path)
    assert %{decision: :allow, change: "loosen-tickets"} = rows[key]
    assert %{decision: :allow, change: nil} = rows[new]

    :ok = Matrix.write(path, %{key => :refuse})
    assert %{decision: :refuse, change: nil} = Matrix.read(path)[key]
  end

  @tag subject: "verification/FR-1234/S5"
  test "a written example replaces one cell, and the action's other cells stay derived",
       %{tmp_dir: dir} do
    written = {Shop.Note, :create, :viewer, :active}
    note = inspect(Shop.Note) <> ".create"
    path = matrix!(dir, [[note, "viewer", "active", "allow"]])
    opts = Matrix.options(file: path, written: [{written, {ClerkCreates, :clerk_creates}}])

    plan = Matrix.plan({Shop.Note, :create}, Shop.Product, opts)
    assert {written, {ClerkCreates, :clerk_creates}} in plan
    assert plan |> Enum.reject(&(elem(&1, 0) == written)) |> Enum.all?(&(elem(&1, 1) == :derived))
    assert length(plan) == 6

    assert Matrix.run(written, {ClerkCreates, :clerk_creates}, Shop.Product, opts) == :allow
    assert Matrix.decide(written, Shop.Product) == :refuse
  end
end
