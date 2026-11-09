defmodule LagrangeApp.ProbeFixture.Content.Task do
  use Ash.Resource, domain: LagrangeApp.ProbeFixture.Content, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
    attribute(:done, :boolean, allow_nil?: false, default: false, public?: true)
    attribute(:visitor_id, :string, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:title, :done, :visitor_id], update: [:title, :done]])
  end
end

defmodule LagrangeApp.ProbeFixture.Content do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(LagrangeApp.ProbeFixture.Content.Task)
  end
end

defmodule LagrangeApp.ProbeFixtureWeb.Operations do
  def operations do
    [
      %{
        slug: :toggle_task,
        kind: :update,
        entity: LagrangeApp.ProbeFixture.Content.Task,
        inputs: [:done]
      },
      %{
        slug: :create_task,
        kind: :create,
        entity: LagrangeApp.ProbeFixture.Content.Task,
        inputs: [:title]
      }
    ]
  end
end

defmodule LagrangeApp.ProbeFixtureWeb.Pages do
  import Plug.Conn

  alias LagrangeApp.ProbeFixture.Content.Task

  def init(action), do: action

  def call(conn, :home), do: page(conn, ~s(<a href="/tasks">Tasks</a> <a href="/gone">Gone</a>))
  def call(conn, :reports), do: page(conn, "<h1>Reports</h1>")
  def call(conn, :owner), do: conn |> send_resp(403, "Owner only") |> halt()

  def call(conn, :tasks) do
    rows =
      for task <- mine(conn) do
        ~s(<li>#{task.title}<form id="toggle_task-#{task.id}" action="/actions/toggle_task" method="post">) <>
          ~s(<input type="hidden" name="id" value="#{task.id}"/>) <>
          ~s(<button type="submit" name="done" value="#{task.done != true}" aria-pressed="false">Done</button></form></li>)
      end

    page(
      conn,
      ~s(<a href="/">Home</a><ul>#{rows}</ul>) <>
        ~s(<form action="/actions/create_task" method="post"><label for="title">Title</label>) <>
        ~s(<input id="title" name="title"/><button type="submit">Add</button></form>)
    )
  end

  def call(conn, :toggle_task) do
    with %{} = task <- Enum.find(mine(conn), &(&1.id == conn.params["id"])) do
      Ash.update!(task, %{done: conn.params["done"] == "true"}, authorize?: false)
    end

    back(conn)
  end

  def call(conn, :create_task) do
    case conn.params["title"] do
      title when title in [nil, ""] ->
        call(conn, :tasks)

      title ->
        Ash.create!(Task, %{title: title, visitor_id: get_session(conn, "visitor_id")},
          authorize?: false
        )

        back(conn)
    end
  end

  defp mine(conn) do
    visitor = get_session(conn, "visitor_id")
    Task |> Ash.read!(authorize?: false) |> Enum.filter(&(&1.visitor_id == visitor))
  end

  defp back(conn), do: conn |> put_resp_header("location", "/tasks") |> send_resp(302, "")

  defp page(conn, body) do
    conn
    |> put_resp_content_type("text/html")
    |> send_resp(200, "<!doctype html><html><body>#{body}</body></html>")
  end
end

defmodule LagrangeApp.ProbeFixtureWeb.Router do
  use Phoenix.Router

  pipeline :browser do
    plug(:fetch_session)
    plug(:visitor)
  end

  scope "/", LagrangeApp.ProbeFixtureWeb do
    pipe_through(:browser)

    get("/", Pages, :home)
    get("/tasks", Pages, :tasks)
    get("/reports", Pages, :reports)
    get("/owner", Pages, :owner)
    post("/actions/toggle_task", Pages, :toggle_task)
    post("/actions/create_task", Pages, :create_task)
  end

  def visitor(conn, _opts) do
    case Plug.Conn.get_session(conn, "visitor_id") do
      nil -> Plug.Conn.put_session(conn, "visitor_id", "v#{System.unique_integer([:positive])}")
      _visitor -> conn
    end
  end
end

defmodule LagrangeApp.ProbeFixtureWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :lagrange_app

  plug(Plug.Parsers, parsers: [:urlencoded])
  plug(Plug.Session, store: :cookie, key: "_probe", signing_salt: "probe-salt")
  plug(LagrangeApp.ProbeFixtureWeb.Router)
end
