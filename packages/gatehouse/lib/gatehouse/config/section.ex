defmodule Gatehouse.Config.Section do
  @moduledoc "A package that claims a key of `.gatehouse.exs` and validates its section."

  @callback key() :: atom()
  @callback validate(keyword()) :: keyword()
end
