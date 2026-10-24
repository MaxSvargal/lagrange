defmodule Ops.Gates.SourceRules.OutsideCalls do
  @moduledoc "Every outside call goes through `Axonn.Http` or a listed exception (`agents/FR-318/S3`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [lib: 0]

  @http "packages/axonn_platform/lib/axonn/http.ex"
  @permitted [
    @http,
    "packages/axonn_site/lib/axonn_site/fetch.ex",
    "packages/axonn_platform/lib/axonn/storage/objects.ex",
    "apps/axonn/lib/axonn/hosting/probe.ex",
    "apps/axonn/lib/mix/tasks/axonn.design.refresh_font_catalog.ex",
    "apps/axonn/lib/mix/tasks/design.vendor_tailwind.ex",
    "apps/axonn/lib/axonn/hosting/ai_gateway.ex",
    "packages/axonn_model_access/lib/axonn/model_access/api/provider/anthropic.ex",
    "packages/axonn_ai/lib/axonn_ai/gateway.ex",
    "packages/axonn_payments/lib/axonn_payments/http.ex"
  ]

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
        @permitted,
        "calls Req outside Axonn.Http; go through Axonn.Http or list the exception"
      ),
      requires("http_calls_req", @http, calls_req, "Axonn.Http does not call Req")
    ]
  end
end
