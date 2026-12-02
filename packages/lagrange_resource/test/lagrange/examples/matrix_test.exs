defmodule Lagrange.Examples.MatrixTest do
  @moduledoc "`verification/FR-1234`: each action's cells, decided by `Ash.can?` and a real call."
  use ExUnit.Case, async: true

  alias Lagrange.Examples.Matrix
  alias Lagrange.Resource.Test.Shop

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

  test "a cell whose check and call agree is decided" do
    assert Matrix.decide({Shop.Note, :create, :clerk, :active}, Shop.Product) == :allow
    assert Matrix.decide({Shop.Note, :create, :viewer, :active}, Shop.Product) == :refuse

    assert {Shop.Note, :create, :viewer, :suspended} in Matrix.cells(
             {Shop.Note, :create},
             Shop.Product
           )
  end
end
