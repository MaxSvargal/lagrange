if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnKit.Gen.Contact do
    @example "mix axonn_kit.gen.contact"
    @moduledoc """
    Adds the contact form: the `ContactMessage` resource in `<App>.Content`,
    a `/contact` page whose form stores a message, `/owner/messages` listing
    them for the owner, and their tests. Needs `owner_area`.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds a contact form and the owner page that lists its messages"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :axonn_kit, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = AxonnKit.app(igniter)
      web_module = AxonnKit.web(igniter)
      web = inspect(web_module)
      dir = AxonnKit.web_dir(igniter)
      domain = AxonnKit.domain(igniter)
      resource = AxonnKit.resource(igniter, ContactMessage)

      igniter
      |> Igniter.compose_task("axonn_kit.gen.backend", [])
      |> AxonnKit.create_module(resource, resource(app, resource, domain, AxonnKit.repo(igniter)))
      |> Ash.Domain.Igniter.add_resource_reference(domain, resource)
      |> Ash.Domain.Igniter.add_new_code_interface(
        domain,
        resource,
        :submit_contact_message,
        "define :submit_contact_message, action: :submit"
      )
      |> Ash.Domain.Igniter.add_new_code_interface(
        domain,
        resource,
        :list_contact_messages,
        "define :list_contact_messages, action: :newest_first"
      )
      |> AxonnKit.create_module(Module.concat(web_module, Contact), component(web, domain))
      |> AxonnKit.create_module(
        Module.concat(web_module, ContactController),
        controller(web, domain)
      )
      |> AxonnKit.create_module(Module.concat(web_module, ContactHTML), """
      defmodule #{web}.ContactHTML do
        use #{web}, :html

        def index(assigns) do
          ~H\"\"\"
          <main>
            <h1>Messages</h1>
            <#{web}.Contact.messages />
          </main>
          \"\"\"
        end
      end
      """)
      |> Igniter.compose_task("axonn_kit.gen.page", ["/contact", "--title", "Contact"])
      |> AxonnKit.insert(
        "#{dir}/controllers/page_html/contact.html.heex",
        "contact_form",
        "</h1>\n",
        "</h1>\n  <#{web}.Contact.contact_form flash={@flash} return_to=\"/contact\" />\n"
      )
      |> AxonnKit.browser_routes(
        "ContactController, :create",
        ~s(post "/contact", ContactController, :create)
      )
      |> AxonnKit.insert(
        dir <> "/router.ex",
        "ContactController, :index",
        "    get \"/\", OwnerController, :index\n",
        "    get \"/\", OwnerController, :index\n    get \"/messages\", ContactController, :index\n"
      )
      |> AxonnKit.insert(
        AxonnKit.module_path(igniter, Module.concat(web_module, OwnerHTML)),
        "/owner/messages",
        "<ul class=\"owner-pages\">\n",
        "<ul class=\"owner-pages\">\n    <li><a href=\"/owner/messages\">Messages</a></li>\n"
      )
      |> AxonnKit.create_module(
        Module.concat(web_module, ContactTest),
        test(app, web, domain, AxonnKit.repo(igniter)),
        :test
      )
    end

    defp resource(app, resource, domain, repo) do
      """
      defmodule #{inspect(resource)} do
        @moduledoc "One message a visitor sent: who they are, how to answer them, and what they wrote."

        use Ash.Resource,
          otp_app: :#{app},
          domain: #{inspect(domain)},
          data_layer: AshPostgres.DataLayer

        postgres do
          table "contact_messages"
          repo #{inspect(repo)}
        end

        actions do
          defaults [:read]

          create :submit do
            accept [:name, :email, :message]
          end

          read :newest_first do
            prepare build(sort: [inserted_at: :desc])
          end
        end

        validations do
          validate match(:email, "^[^@\\\\s]+@[^@\\\\s]+$"), message: "is not an email address"
        end

        attributes do
          uuid_primary_key :id

          attribute :name, :string do
            allow_nil? false
            public? true
            constraints max_length: 200
          end

          attribute :email, :string do
            allow_nil? false
            public? true
            constraints max_length: 320
          end

          attribute :message, :string do
            allow_nil? false
            public? true
            constraints max_length: 5000
          end

          create_timestamp :inserted_at, public?: true
        end
      end
      """
    end

    defp component(web, domain) do
      """
      defmodule #{web}.Contact do
        @moduledoc "The contact form and the messages it stored."

        use #{web}, :html

        @doc "The form a visitor sends a message with. It posts to `/contact`."
        attr :flash, :map, default: %{}
        attr :return_to, :string, default: "/"

        def contact_form(assigns) do
          ~H\"\"\"
          <form action="/contact" method="post" class="contact-form">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <input type="hidden" name="return_to" value={@return_to} />
            <p :if={Phoenix.Flash.get(@flash, :info)} role="status">
              {Phoenix.Flash.get(@flash, :info)}
            </p>
            <p :if={Phoenix.Flash.get(@flash, :error)} role="alert">
              {Phoenix.Flash.get(@flash, :error)}
            </p>
            <label>
              Name <input type="text" name="message[name]" required maxlength="200" />
            </label>
            <label>
              Email <input type="email" name="message[email]" required maxlength="320" />
            </label>
            <label>
              Message <textarea name="message[message]" required maxlength="5000"></textarea>
            </label>
            <button type="submit">Send</button>
          </form>
          \"\"\"
        end

        @doc "Every stored message, newest first."
        def messages(assigns) do
          assigns = assign(assigns, :messages, #{inspect(domain)}.list_contact_messages!())

          ~H\"\"\"
          <p :if={@messages == []}>No messages yet.</p>
          <ul :if={@messages != []} class="messages">
            <li :for={message <- @messages}>
              <strong>{message.name}</strong>
              <a href={"mailto:" <> message.email}>{message.email}</a>
              <time datetime={DateTime.to_iso8601(message.inserted_at)}>
                {Calendar.strftime(message.inserted_at, "%Y-%m-%d %H:%M")}
              </time>
              <p>{message.message}</p>
            </li>
          </ul>
          \"\"\"
        end
      end
      """
    end

    defp controller(web, domain) do
      """
      defmodule #{web}.ContactController do
        use #{web}, :controller

        def create(conn, params) do
          fields = Map.take(Map.get(params, "message", %{}), ~w(name email message))

          conn =
            case #{inspect(domain)}.submit_contact_message(fields) do
              {:ok, _message} ->
                put_flash(conn, :info, "Thanks, your message was sent.")

              {:error, _invalid} ->
                put_flash(conn, :error, "Please give your name, an email address and a message.")
            end

          redirect(conn, to: return_to(params))
        end

        def index(conn, _params), do: render(conn, :index)

        defp return_to(%{"return_to" => path}) when is_binary(path) do
          if path =~ ~r{\\A/(?!/)[A-Za-z0-9_./-]*\\z}, do: path, else: "/"
        end

        defp return_to(_params), do: "/"
      end
      """
    end

    defp test(app, web, domain, repo) do
      domain = inspect(domain)

      """
      defmodule #{web}.ContactTest do
        use ExUnit.Case, async: false

        import Phoenix.ConnTest
        import PhoenixTest
        import Plug.Conn, only: [put_req_header: 3]

        @endpoint #{web}.Endpoint

        setup do
          :ok = Ecto.Adapters.SQL.Sandbox.checkout(#{inspect(repo)})
          {:ok, conn: build_conn()}
        end

        test "a sent message is stored, and the sender is thanked on the contact page", %{conn: conn} do
          conn
          |> visit("/contact")
          |> send_message(email: "ada@example.com")
          |> assert_path("/contact")
          |> assert_has("[role=status]", text: "Thanks")

          assert [%{name: "Ada", email: "ada@example.com"}] = #{domain}.list_contact_messages!()
        end

        test "an incomplete message is not stored, and the sender is told", %{conn: conn} do
          conn
          |> visit("/contact")
          |> send_message(email: "not an address")
          |> assert_path("/contact")
          |> assert_has("[role=alert]")

          assert #{domain}.list_contact_messages!() == []
        end

        test "the redirect after sending never leaves the site, and the message is kept" do
          for return_to <- [
                "//elsewhere.example",
                "/%09/elsewhere.example",
                "/\\t/elsewhere.example",
                "/\\\\elsewhere.example",
                "https://elsewhere.example"
              ] do
            conn =
              post(build_conn(), "/contact", %{
                "message" => %{"name" => "Ada", "email" => "ada@example.com", "message" => "Hi"},
                "return_to" => return_to
              })

            assert redirected_to(conn) == "/", return_to
          end

          assert length(#{domain}.list_contact_messages!()) == 5
        end

        test "the owner reads every message", %{conn: conn} do
          {:ok, _message} =
            #{domain}.submit_contact_message(%{
              "name" => "Ada",
              "email" => "ada@example.com",
              "message" => "Hello there"
            })

          conn
          |> put_req_header("authorization", owner_credentials())
          |> visit("/owner/messages")
          |> assert_has(".messages", text: "Hello there")
          |> assert_has(".messages", text: "ada@example.com")
        end

        test "a visitor is asked for the password before the messages", %{conn: conn} do
          assert conn |> get("/owner/messages") |> response(401)
        end

        defp send_message(session, email: email) do
          session
          |> fill_in("Name", with: "Ada")
          |> fill_in("Email", with: email)
          |> fill_in("Message", with: "Hello there")
          |> click_button("Send")
        end

        defp owner_credentials do
          Plug.BasicAuth.encode_basic_auth(
            "owner",
            Application.fetch_env!(:#{app}, :owner_password)
          )
        end
      end
      """
    end
  end
end
