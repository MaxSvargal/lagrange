defmodule Ops.Gates.SourceRules.ViewInternals do
  @moduledoc "Web test support reads a view only through rendering: no `:sys.get_state`, `:sys.replace_state` or `:erlang.trace` (`testing/FR-045`)."

  import Ops.Gates.SourceRules

  @sources ["apps/axonn_web/test/support/**/*.{ex,exs}"]
  @client_proxy ["apps/axonn_web/test/support/browser_merge.ex"]
  @calls [{:sys, :get_state}, {:sys, :replace_state}, {:erlang, :trace}]

  def rules do
    [
      only_in(
        "view_internals",
        @sources,
        ast(&internals?/1),
        @client_proxy,
        "reads or traces a process behind a view; observe the view through render/1 and fire its redraws with AxonnWeb.RedrawTest.fire/2"
      )
    ]
  end

  defp internals?({{:., _, [module, function]}, _, _args}) when is_atom(module),
    do: {module, function} in @calls

  defp internals?(_node), do: false
end
