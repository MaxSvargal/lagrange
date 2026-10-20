defmodule Axonn.TestKit.ConnCase do
  @moduledoc """
  The conn case core (`testing/FR-055`): a request through the product's
  endpoint, in the test process, instead of a browser. It takes the data
  case's options plus `endpoint:`; `repo:` is optional, and without it the
  case only opens the test's owner record. Each test receives `conn`, a
  fresh `Phoenix.ConnTest.build_conn/0`, merged into the `context:` map.
  With `imports: true`, the default, each test module imports
  `Phoenix.ConnTest`, `Plug.Conn` and the kit's surface and sets `@endpoint`.
  """

  alias Axonn.TestKit.DataCase

  defmacro __using__(opts) do
    Axonn.TestKit.Switch.check!()

    quote bind_quoted: [opts: opts] do
      use ExUnit.CaseTemplate
      alias Axonn.TestKit.DataCase, as: Core
      @conn_case [core: Core] ++ opts
      def __data_case__, do: @conn_case
      setup_all tags, do: Axonn.TestKit.Shares.claim_tags(tags)

      if Keyword.get(opts, :imports, true) do
        using do
          Axonn.TestKit.ConnCase.imports(@conn_case[:endpoint])
        end
      end

      setup tags do
        Axonn.TestKit.ConnCase.setup(tags, @conn_case)
      end
    end
  end

  @doc false
  def imports(endpoint) do
    quote do
      @endpoint unquote(endpoint)
      import Plug.Conn
      import Phoenix.ConnTest
      unquote(DataCase.imports())
    end
  end

  @doc false
  def setup(tags, config) do
    if config[:repo] do
      DataCase.setup_sandbox(tags, config)
      Axonn.TestKit.IdleDb.track(tags)
    else
      DataCase.start_owner(tags)
    end

    DataCase.call(config[:bind], tags)
    context = DataCase.context(config[:context], tags)
    {:ok, Map.put_new(context, :conn, Phoenix.ConnTest.build_conn())}
  end
end
