if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnGen.Gen.OwnerArea do
    @example "mix axonn_gen.gen.owner_area"
    @moduledoc """
    Adds the owner area: `/owner` behind `ADMIN_PASSWORD`, the `:owner`
    pipeline other items route their owner pages through, and its test.
    With accounts, also the page where the owner sets a person's password.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds a password-protected owner area at /owner"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :axonn_gen, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = AxonnGen.app(igniter)
      web_module = AxonnGen.web(igniter)
      web = inspect(web_module)
      dir = AxonnGen.web_dir(igniter)

      igniter
      |> router(app, web, dir)
      |> AxonnGen.create_module(Module.concat(web_module, OwnerController), """
      defmodule #{web}.OwnerController do
        use #{web}, :controller

        def index(conn, _params), do: render(conn, :index)
      end
      """)
      |> AxonnGen.create_module(Module.concat(web_module, OwnerHTML), """
      defmodule #{web}.OwnerHTML do
        use #{web}, :html

        def index(assigns) do
          ~H\"\"\"
          <main>
            <h1>Owner area</h1>
            <ul class="owner-pages">
            </ul>
          </main>
          \"\"\"
        end
      end
      """)
      |> AxonnGen.create_once("config/runtime.exs", "import Config\n")
      |> AxonnGen.append("config/runtime.exs", "ADMIN_PASSWORD", """

      if password = System.get_env("ADMIN_PASSWORD") do
        config :#{app}, :owner_password, password
      end
      """)
      |> AxonnGen.append(
        "config/test.exs",
        ":owner_password",
        "\nconfig :#{app}, :owner_password, \"owner-test-password\"\n"
      )
      |> AxonnGen.create_module(
        Module.concat(web_module, OwnerAreaTest),
        test(app, web),
        :test
      )
      |> AxonnGen.Accounts.Igniter.rewrite(&AxonnGen.Accounts.owner_area/2)
    end

    defp router(igniter, app, web, dir) do
      igniter
      |> AxonnGen.insert(
        dir <> "/router.ex",
        "pipeline :owner do",
        ~s(  scope "/", #{web} do\n),
        """
          pipeline :owner do
            plug :owner_only
          end

          scope "/owner", #{web} do
            pipe_through [:browser, :owner]

            get "/", OwnerController, :index
          end

          scope "/", #{web} do
        """
      )
      |> AxonnGen.insert(dir <> "/router.ex", "defp owner_only(", ~r/\nend\s*\z/, """

        defp owner_only(conn, _opts) do
          case Application.get_env(:#{app}, :owner_password) do
            password when is_binary(password) and password != "" ->
              Plug.BasicAuth.basic_auth(conn, username: "owner", password: password)

            _unset ->
              conn
              |> Plug.Conn.put_resp_content_type("text/plain")
              |> Plug.Conn.send_resp(403, "Set ADMIN_PASSWORD to open the owner area.")
              |> Plug.Conn.halt()
          end
        end
      end
      """)
    end

    defp test(app, web) do
      """
      defmodule #{web}.OwnerAreaTest do
        use ExUnit.Case, async: false

        import Phoenix.ConnTest
        import PhoenixTest
        import Plug.Conn, only: [put_req_header: 3]

        @endpoint #{web}.Endpoint

        test "the owner opens the owner area with the password" do
          build_conn()
          |> put_req_header("authorization", Plug.BasicAuth.encode_basic_auth("owner", password()))
          |> visit("/owner")
          |> assert_has("h1", text: "Owner area")
        end

        test "a visitor is asked for the password" do
          assert build_conn() |> get("/owner") |> response(401)
        end

        test "the owner area stays locked while no password is set" do
          password = password()
          Application.delete_env(:#{app}, :owner_password)
          on_exit(fn -> Application.put_env(:#{app}, :owner_password, password) end)

          assert build_conn() |> get("/owner") |> response(403)
        end

        defp password, do: Application.fetch_env!(:#{app}, :owner_password)
      end
      """
    end
  end
end
