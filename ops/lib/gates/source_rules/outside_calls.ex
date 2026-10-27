defmodule Ops.Gates.SourceRules.OutsideCalls do
  @moduledoc "Every outside call goes through `Lagrange.Http` or a listed exception (`agents/FR-318/S3`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [lib: 0, seam: 1]

  @http "packages/lagrange_platform/lib/lagrange/http.ex"
  @impl true
  def rules do
    calls_req =
      ast(fn
        {{:., _, [{:__aliases__, _, [:Req | _]}, fun]}, _, _} when is_atom(fun) -> true
        _node -> false
      end)

    [
      only_in(
        "req_through_http",
        lib(),
        calls_req,
        seam("req_through_http"),
        "calls Req outside Lagrange.Http; go through Lagrange.Http or list the exception"
      ),
      requires("http_calls_req", @http, calls_req, "Lagrange.Http does not call Req")
    ]
  end
end
