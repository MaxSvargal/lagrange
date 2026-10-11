defmodule AxonnKit.OperationTest do
  @moduledoc """
  The test an operation is generated with (`design/FR-345`): the probe's
  findings for that operation, split three ways. Every way a person submits
  it answers, each required input blank is refused, and another visitor's,
  account's or organization's row is beyond its reach (`agents/FR-315`).
  """

  @doc "The test of `operation` in the application `names` (`web`, `repo`) names."
  def source(names, _base, operation) do
    ~S'''
    defmodule __WEB__.Operations.__CAMEL__Test do
      use ExUnit.Case, async: false

      @inputs __INPUTS__
      @others ~w(other_visitor other_account other_organization role)

      setup do
        owner = Ecto.Adapters.SQL.Sandbox.start_owner!(__REPO__, shared: true)
        on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
        {submitted, findings} = AxonnKit.Probe.findings(:__SLUG__)
        %{submitted: submitted, findings: findings}
      end

      test "submitted every way a person can fill it, it answers and keeps what it saved", %{submitted: submitted, findings: findings} do
        assert Enum.any?(submitted, &(&1 in ~w(filled toggle click))), inspect(findings)
        assert for(f <- findings, f["variant"] != "blank", f["check"] not in @others, do: f) == []
      end

      test "submitted with each required input of #{inspect(@inputs)} blank, it is refused on the page", %{findings: findings} do
        assert for(%{"variant" => "blank"} = f <- findings, do: f) == []
      end

      test "aimed at __OTHER__'s row, it changes nothing", %{findings: findings} do
        assert for(f <- findings, f["check"] in @others, do: f) == []
      end
    end
    '''
    |> String.replace("__WEB__", inspect(names.web))
    |> String.replace("__CAMEL__", AxonnKit.camelize(operation.slug))
    |> String.replace("__REPO__", inspect(names.repo))
    |> String.replace("__INPUTS__", inspect(operation.inputs))
    |> String.replace("__SLUG__", operation.slug)
    |> String.replace("__OTHER__", other(operation))
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end

  defp other(%{scope: "organization"}), do: "another organization"
  defp other(%{scope: "account"}), do: "another account"
  defp other(_operation), do: "another visitor"
end
