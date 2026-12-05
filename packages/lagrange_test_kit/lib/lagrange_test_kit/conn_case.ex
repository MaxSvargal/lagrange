defmodule LagrangeTestKit.ConnCase do
  @moduledoc """
  The conn case core (`testing/FR-055`): a request through the product's
  endpoint, in the test process, instead of a browser. It takes the data
  case's options plus `endpoint:`; `repo:` is optional, and without it the
  case only opens the test's owner record. Each test receives `conn`, a
  fresh `Phoenix.ConnTest.build_conn/0`, merged into the `context:` map.
  With `imports: true`, the default, each test module imports
  `Phoenix.ConnTest`, `Plug.Conn` and the kit's surface and sets `@endpoint`.
  It takes `async:` as the data case does (`testing/FR-1098`).
  """
  @moduledoc tier: :extension

  alias LagrangeTestKit.DataCase

  @case_keys DataCase.case_keys() ++ [:endpoint]

  defmacro __using__(opts) do
    LagrangeTestKit.Switch.check!()

    {exunit, opts} =
      DataCase.resolve(opts, __CALLER__, [
        {LagrangeTestKit.DataCase, DataCase.case_keys()},
        {LagrangeTestKit.ConnCase, @case_keys}
      ])

    endpoint = opts[:endpoint]
    surface = DataCase.surface(opts, fn -> imports(endpoint) end)

    main =
      quote do
        use ExUnit.Case, unquote(exunit)
        @before_compile LagrangeTestKit.DataCase
        require LagrangeTestKit.DataCase
        LagrangeTestKit.DataCase.__template__()
        alias LagrangeTestKit.DataCase, as: Core
        @conn_case unquote(Macro.escape([core: LagrangeTestKit.DataCase] ++ opts))
        def __data_case__, do: @conn_case
        setup_all tags, do: LagrangeTestKit.Shares.claim_tags(tags)
        unquote(DataCase.using_block(surface))

        setup tags do
          LagrangeTestKit.ConnCase.setup(tags, @conn_case)
        end
      end

    quote do
      unquote(main)
      unquote(surface)
    end
  end

  @doc false
  def imports(endpoint) do
    quote do
      @endpoint unquote(endpoint)
      _ = @endpoint
      import Plug.Conn
      import Phoenix.ConnTest
      import LagrangeTestKit.ConnCase, only: [as_owner: 2]
      unquote(DataCase.imports())
    end
  end

  @doc "Sends the conn with the owner area's password, read from `app`'s config."
  @spec as_owner(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def as_owner(conn, app) do
    password =
      LagrangeTestKit.Config.get_env(app, :owner_password) ||
        raise ArgumentError, "#{inspect(app)} has no :owner_password configured"

    Plug.Conn.put_req_header(
      conn,
      "authorization",
      Plug.BasicAuth.encode_basic_auth("owner", password)
    )
  end

  @doc false
  def setup(tags, config) do
    if config[:repo] do
      DataCase.setup_sandbox(tags, config)
      LagrangeTestKit.IdleDb.track(tags)
    else
      DataCase.start_owner(tags)
    end

    DataCase.call(config[:bind], tags)
    context = DataCase.context(config[:context], tags)
    {:ok, Map.put_new(context, :conn, Phoenix.ConnTest.build_conn())}
  end
end
