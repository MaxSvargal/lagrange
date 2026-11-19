defmodule LagrangeApp.ProbeDrawnWeb.Operations do
  def operations do
    [
      %{
        slug: :create_task,
        kind: :create,
        entity: LagrangeApp.ProbeFixture.Content.Task,
        inputs: [:title]
      }
    ]
  end
end

defmodule LagrangeApp.ProbeDrawnWeb.Pages do
  import Plug.Conn

  def init(action), do: action

  def call(conn, :home) do
    conn
    |> put_resp_content_type("text/html")
    |> send_resp(
      200,
      ~s(<!doctype html><html><body><form action="/actions/create_task" method="post">) <>
        ~s(<label for="id">Title</label><input id="id" name="id"/><button type="submit">Add</button>) <>
        ~s(</form></body></html>)
    )
  end

  def call(conn, :create_task), do: conn |> put_resp_header("location", "/") |> send_resp(302, "")
end

defmodule LagrangeApp.ProbeDrawnWeb.Router do
  use Phoenix.Router

  pipeline :browser do
    plug(:fetch_session)
  end

  scope "/", LagrangeApp.ProbeDrawnWeb do
    pipe_through(:browser)

    get("/", Pages, :home)
    post("/actions/create_task", Pages, :create_task)
  end
end

defmodule LagrangeApp.ProbeDrawnWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :lagrange_app

  plug(Plug.Parsers, parsers: [:urlencoded])
  plug(Plug.Session, store: :cookie, key: "_probe", signing_salt: "probe-salt")
  plug(LagrangeApp.ProbeDrawnWeb.Router)
end
