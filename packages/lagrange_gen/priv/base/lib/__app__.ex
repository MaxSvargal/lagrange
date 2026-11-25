defmodule MyApp do
  @moduledoc "The application. Its modules outside a domain call any domain."
  use Boundary, check: [in: false, out: false]
end
