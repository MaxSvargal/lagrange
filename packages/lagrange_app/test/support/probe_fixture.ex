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

defmodule LagrangeApp.ProbeAccounts.User do
  use Ash.Resource, domain: LagrangeApp.ProbeAccounts, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:email, :string, public?: true)
    attribute(:visitor_id, :string, public?: true)
    attribute(:ordinal, :integer, public?: true)
  end

  actions do
    defaults([:read, :destroy])
  end
end

defmodule LagrangeApp.ProbeAccounts.Note do
  use Ash.Resource,
    domain: LagrangeApp.ProbeAccounts,
    data_layer: Ash.DataLayer.Ets,
    primary_read_warning?: false

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
    attribute(:visitor_id, :string, public?: true)
    attribute(:user_id, :uuid, public?: true)
    attribute(:sample_of, :uuid, public?: true)
    attribute(:ordinal, :integer, public?: true)
  end

  actions do
    defaults([:destroy, update: [:title]])

    read :read do
      primary?(true)
      prepare(build(sort: [ordinal: :asc]))
    end
  end
end

defmodule LagrangeApp.ProbeAccounts.Memo do
  use Ash.Resource, domain: LagrangeApp.ProbeAccounts, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
    attribute(:visitor_id, :string, public?: true)
    attribute(:user_id, :uuid, public?: true)
  end

  actions do
    defaults([:read, :destroy, update: [:title]])
  end
end

defmodule LagrangeApp.ProbeAccounts.PublicItem do
  use Ash.Resource,
    domain: LagrangeApp.ProbeAccounts,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:user_id, :uuid, public?: true)
  end

  actions do
    defaults([:read, :destroy])
  end

  policies do
    policy always() do
      authorize_if(always())
    end
  end
end

defmodule LagrangeApp.ProbeAccounts.PrivateItem do
  use Ash.Resource,
    domain: LagrangeApp.ProbeAccounts,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:user_id, :uuid, public?: true)
  end

  actions do
    defaults([:read, :destroy])
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(user_id == ^actor(:id)))
    end

    policy action_type(:destroy) do
      authorize_if(always())
    end
  end
end

defmodule LagrangeApp.ProbeAccounts.PublicOrder do
  use Ash.Resource, domain: LagrangeApp.ProbeAccounts, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:user_id, :uuid, public?: true)
  end

  relationships do
    belongs_to(:item, LagrangeApp.ProbeAccounts.PublicItem, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, :destroy])
  end
end

defmodule LagrangeApp.ProbeAccounts.PrivateOrder do
  use Ash.Resource, domain: LagrangeApp.ProbeAccounts, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:user_id, :uuid, public?: true)
  end

  relationships do
    belongs_to(:item, LagrangeApp.ProbeAccounts.PrivateItem, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, :destroy])
  end
end

defmodule LagrangeApp.ProbeAccounts do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(LagrangeApp.ProbeAccounts.User)
    resource(LagrangeApp.ProbeAccounts.Note)
    resource(LagrangeApp.ProbeAccounts.Memo)
    resource(LagrangeApp.ProbeAccounts.PublicItem)
    resource(LagrangeApp.ProbeAccounts.PrivateItem)
    resource(LagrangeApp.ProbeAccounts.PublicOrder)
    resource(LagrangeApp.ProbeAccounts.PrivateOrder)
  end
end

defmodule LagrangeApp.ProbeAccountsWeb.Who do
  def from_session(session) do
    user =
      case session["user_id"] do
        nil -> nil
        id -> Ash.get!(LagrangeApp.ProbeAccounts.User, id, authorize?: false)
      end

    %{user: user, organization_id: nil}
  end
end

defmodule LagrangeApp.ProbeAccountsWeb.Operations do
  alias LagrangeApp.ProbeAccounts.{Memo, Note, PrivateOrder, PublicOrder}

  def operations do
    [
      %{slug: :edit_note, kind: :update, entity: Note, inputs: [:title]},
      %{slug: :rename_note, kind: :update, entity: Note, inputs: [:title]},
      %{slug: :edit_memo, kind: :update, entity: Memo, inputs: [:title]},
      %{slug: :order_public, kind: :create, entity: PublicOrder, inputs: [:item_id]},
      %{slug: :order_private, kind: :create, entity: PrivateOrder, inputs: [:item_id]}
    ]
  end
end

defmodule LagrangeApp.ProbeAccountsWeb.Pages do
  import Plug.Conn

  alias LagrangeApp.ProbeAccounts.{Memo, Note, PrivateItem, PrivateOrder, PublicItem}
  alias LagrangeApp.ProbeAccounts.{PublicOrder, User}

  @sample "5a3f7b2e-0000-4000-8000-000000000001"

  def init(action), do: action

  def call(conn, :home),
    do:
      page(
        conn,
        ~s(<a href="/notes">Notes</a> <a href="/memos">Memos</a> <a href="/orders">Orders</a>) <>
          ~s( <a href="/sign-up">Sign up</a>)
      )

  def call(conn, :sign_up_form) do
    page(
      conn,
      ~s(<form id="sign-up" action="/sign-up" method="post">) <>
        ~s(<input type="hidden" name="_csrf_token" value="token"/>) <>
        ~s(<label for="email">Email</label><input id="email" name="email"/>) <>
        ~s(<label for="password">Password</label><input id="password" name="password"/>) <>
        ~s(<button type="submit">Sign up</button></form>)
    )
  end

  def call(conn, :sign_up) do
    visitor = get_session(conn, "visitor_id")

    user =
      Ash.Seed.seed!(User, %{
        email: conn.params["email"],
        visitor_id: visitor,
        ordinal: System.unique_integer([:monotonic, :positive])
      })

    Ash.Seed.seed!(Note, %{
      title: "Welcome",
      visitor_id: visitor,
      user_id: user.id,
      sample_of: @sample,
      ordinal: user.ordinal
    })

    conn |> put_session("user_id", user.id) |> back("/")
  end

  def call(conn, :notes), do: page(conn, notes(conn))
  def call(conn, :memos), do: page(conn, memos(conn))
  def call(conn, :orders), do: page(conn, orders(conn))

  def call(conn, :edit_note) do
    edit(conn, Note, :notes, &(&1.visitor_id == visitor(conn) or &1.user_id == user_id(conn)))
  end

  def call(conn, :rename_note), do: edit(conn, Note, :notes, fn _row -> true end)
  def call(conn, :edit_memo), do: edit(conn, Memo, :memos, &(&1.user_id == user_id(conn)))
  def call(conn, :order_public), do: order(conn, PublicItem, PublicOrder)
  def call(conn, :order_private), do: order(conn, PrivateItem, PrivateOrder)

  defp edit(conn, resource, page, allowed?) do
    case conn.params["title"] do
      blank when blank in [nil, ""] ->
        refused(conn, page, "Title is required.")

      title ->
        with {:ok, row} <- Ash.get(resource, conn.params["id"], authorize?: false),
             true <- allowed?.(row) do
          Ash.update!(row, %{title: title}, authorize?: false)
        end

        back(conn, "/#{page}")
    end
  end

  defp order(conn, item, order) do
    user = user(conn)

    case Ash.get(item, conn.params["item_id"] || "", actor: user) do
      {:ok, found} ->
        Ash.Seed.seed!(order, %{item_id: found.id, user_id: user.id})
        back(conn, "/orders")

      _unreadable ->
        refused(conn, :orders, "Item was not found.")
    end
  end

  defp notes(conn) do
    rows =
      for note <- mine(Note, &(&1.visitor_id == visitor(conn))) do
        ~s(<li>#{note.title}) <>
          titled("edit_note", note, "Save") <> titled("rename_note", note, "Rename") <> "</li>"
      end

    ~s(<a href="/">Home</a><ul>#{rows}</ul>)
  end

  defp memos(conn) do
    rows =
      for memo <- mine(Memo, &(&1.user_id == user_id(conn))),
          do: ~s(<li>#{memo.title}) <> titled("edit_memo", memo, "Save") <> "</li>"

    ~s(<a href="/">Home</a><ul>#{rows}</ul>)
  end

  defp orders(conn) do
    user = user(conn)
    public = PublicItem |> Ash.read!(actor: user) |> options()
    private = PrivateItem |> Ash.read!(actor: user) |> options()

    placed =
      for resource <- [PublicOrder, PrivateOrder],
          order <- Ash.read!(resource, authorize?: false),
          order.user_id == user_id(conn),
          do: "<li>#{order.item_id}</li>"

    ~s(<a href="/">Home</a><ul>#{placed}</ul>) <>
      ordering("order_public", public) <> ordering("order_private", private)
  end

  defp options(items),
    do: Enum.map_join(items, &~s(<option value="#{&1.id}">#{&1.name}</option>))

  defp ordering(slug, options) do
    ~s(<form action="/actions/#{slug}" method="post">) <>
      ~s(<label for="#{slug}-item">Item</label>) <>
      ~s(<select id="#{slug}-item" name="item_id">#{options}</select>) <>
      ~s(<button type="submit">Order</button></form>)
  end

  defp titled(slug, row, button) do
    ~s(<form id="#{slug}-#{row.id}" action="/actions/#{slug}" method="post">) <>
      ~s(<input type="hidden" name="id" value="#{row.id}"/>) <>
      ~s(<label for="#{slug}-title-#{row.id}">Title</label>) <>
      ~s(<input id="#{slug}-title-#{row.id}" name="title" value="#{row.title}"/>) <>
      ~s(<button type="submit">#{button}</button></form>)
  end

  defp mine(resource, owned?),
    do: resource |> Ash.read!(authorize?: false) |> Enum.filter(owned?)

  defp refused(conn, page, said),
    do: back(conn, "/#{page}?" <> URI.encode_query(%{"error" => said}))

  defp visitor(conn), do: get_session(conn, "visitor_id")
  defp user_id(conn), do: get_session(conn, "user_id")

  defp user(conn) do
    case user_id(conn) do
      nil -> nil
      id -> Ash.get!(User, id, authorize?: false)
    end
  end

  defp back(conn, to), do: conn |> put_resp_header("location", to) |> send_resp(302, "")

  defp page(conn, body) do
    said =
      case conn.params["error"] do
        nil -> ""
        error -> ~s(<p data-generated="errors">#{error}</p>)
      end

    conn
    |> put_resp_content_type("text/html")
    |> send_resp(200, "<!doctype html><html><body>#{said}#{body}</body></html>")
  end
end

defmodule LagrangeApp.ProbeAccountsWeb.Router do
  use Phoenix.Router

  pipeline :browser do
    plug(:fetch_session)
    plug(:visitor)
  end

  scope "/", LagrangeApp.ProbeAccountsWeb do
    pipe_through(:browser)

    get("/", Pages, :home)
    get("/sign-up", Pages, :sign_up_form)
    post("/sign-up", Pages, :sign_up)
    get("/notes", Pages, :notes)
    get("/memos", Pages, :memos)
    get("/orders", Pages, :orders)
    post("/actions/edit_note", Pages, :edit_note)
    post("/actions/rename_note", Pages, :rename_note)
    post("/actions/edit_memo", Pages, :edit_memo)
    post("/actions/order_public", Pages, :order_public)
    post("/actions/order_private", Pages, :order_private)
  end

  def visitor(conn, _opts) do
    case Plug.Conn.get_session(conn, "visitor_id") do
      nil -> Plug.Conn.put_session(conn, "visitor_id", "v#{System.unique_integer([:positive])}")
      _visitor -> conn
    end
  end
end

defmodule LagrangeApp.ProbeAccountsWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :lagrange_app

  plug(Plug.Parsers, parsers: [:urlencoded])
  plug(Plug.Session, store: :cookie, key: "_probe_accounts", signing_salt: "probe-salt")
  plug(LagrangeApp.ProbeAccountsWeb.Router)
end
