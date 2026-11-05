defmodule Lagrange.Loop do
  @moduledoc """
  Runs a product's OpenSpec change through a coding loop
  (`coding-loop/FR-001` to `coding-loop/FR-053`): `mix lagrange.loop`.
  """
  @moduledoc tier: :public
  use Boundary, exports: [Config]
end
