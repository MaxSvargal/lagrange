defmodule LiveOptimistic.ServiceWorkerTest do
  use ExUnit.Case, async: true

  import Plug.Test

  alias LiveOptimistic.ServiceWorker

  @tag scenario: "web-shell/FR-1958/S3"
  test "the worker is served with its scope header and other paths pass on" do
    served = ServiceWorker.call(conn(:get, "/live_optimistic_sw.js"), ServiceWorker.init([]))

    assert served.halted
    assert served.status == 200
    assert Plug.Conn.get_resp_header(served, "service-worker-allowed") == ["/"]
    assert Plug.Conn.get_resp_header(served, "cache-control") == ["no-cache"]
    assert [type] = Plug.Conn.get_resp_header(served, "content-type")
    assert type =~ "text/javascript"
    assert served.resp_body =~ "live-optimistic-pages"

    other = conn(:get, "/other")
    assert ServiceWorker.call(other, []) == other

    posted = conn(:post, "/live_optimistic_sw.js")
    assert ServiceWorker.call(posted, []) == posted
  end
end
