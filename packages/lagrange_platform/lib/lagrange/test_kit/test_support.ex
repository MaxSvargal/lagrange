if Mix.env() == :test do
  defmodule Lagrange.Platform.TestSupport do
    use Boundary, top_level?: true, check: [in: false, out: false]
    @moduledoc false
  end
end
