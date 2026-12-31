defmodule LagrangeTestKit.Property do
  @moduledoc """
  The run count of a property check that touches the database
  (`testing/FR-1474`). The gate is the `LAGRANGE_GATE` variable, `prepush`
  when unset.

      property "a tenant reads its own rows" do
        check all(row <- row(), max_runs: Property.runs()) do
  """
  @moduledoc tier: :public

  alias LagrangeTestKit.Env

  @runs %{"precommit" => 25, "prepush" => 100, "nightly" => 500}

  @doc "The cases of a check under the running gate: #{@runs["precommit"]} in precommit, #{@runs["prepush"]} in prepush, #{@runs["nightly"]} in the nightly run."
  @spec runs() :: pos_integer()
  def runs do
    gate = if (name = Env.get("LAGRANGE_GATE")) in [nil, ""], do: "prepush", else: name

    @runs[gate] ||
      raise ArgumentError, "LAGRANGE_GATE=#{gate} is not one of #{inspect(Map.keys(@runs))}"
  end

  @doc "`count` cases under every gate, for the `reason` the check states."
  @spec runs(pos_integer(), String.t()) :: pos_integer()
  def runs(count, reason)
      when is_integer(count) and count > 0 and is_binary(reason) and reason != "",
      do: count
end
