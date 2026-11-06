if Mix.env() == :test do
  defmodule Lagrange.Examples.Routes do
    use Boundary, top_level?: true, check: [in: false, out: false]

    @moduledoc """
    `use Lagrange.Examples.Routes, router: R, endpoint: E, case: C, role: role, requires: hooks, sign_in: path`
    derives, for every live route of `R`, a signed-out visit and a signed-in
    mount (`verification/FR-060`). `C` is the app's conn case and `role` the
    `signed_in:` tag it signs in with. A route whose `live_session` mounts one
    of `requires` (`{module, arg}` `on_mount` hooks) redirects signed out to
    `sign_in` and mounts signed in; any other route is public and mounts.
    Path parameters are filled with fresh ids for a signed-out visit. A route
    with a path parameter has no signed-in mount, and no route has an
    other-tenant case: no live view declares a `@resource` to build a record
    from. Each is listed by `__lagrange_underivable__/0`, as is every path in
    `fixtures:` (a screen whose table a test creates). A signed-in visit is
    admitted when it answers 200 or redirects anywhere but `sign_in`.
    """
    @moduledoc tier: :extension

    @param_reason "a path parameter names no record: no live view declares a @resource"

    defmacro __using__(opts) do
      router = Macro.expand(Keyword.fetch!(opts, :router), __CALLER__)
      endpoint = Macro.expand(Keyword.fetch!(opts, :endpoint), __CALLER__)
      conn_case = Macro.expand(Keyword.fetch!(opts, :case), __CALLER__)
      role = Keyword.fetch!(opts, :role)
      requires = Lagrange.Examples.Literal.value(Keyword.fetch!(opts, :requires), __CALLER__)
      sign_in = Keyword.fetch!(opts, :sign_in)
      fixtures = Keyword.get(opts, :fixtures, [])
      {examples, underivable} = plan(router, requires)

      underivable =
        underivable ++
          for path <- fixtures,
              do: {path, "signed in: its table exists only inside the test that uses it"}

      tests =
        for {path, kind} <- examples do
          signed_out =
            quote do
              @tag scenario: unquote(if kind == :redirects, do: "verification/FR-060/S1")
              @tag subject: unquote("#{inspect(router)}#{path}/signed_out")
              test unquote("#{path} signed out"), %{conn: conn} do
                Lagrange.Examples.Routes.run(
                  conn,
                  @endpoint,
                  unquote(path),
                  unquote(kind),
                  unquote(sign_in)
                )
              end
            end

          signed_in =
            if kind == :redirects and not String.contains?(path, ":") and path not in fixtures do
              quote do
                @tag subject: unquote("#{inspect(router)}#{path}/signed_in")
                @tag signed_in: unquote(role)
                test unquote("#{path} signed in"), %{conn: conn} do
                  Lagrange.Examples.Routes.run(
                    conn,
                    @endpoint,
                    unquote(path),
                    :admitted,
                    unquote(sign_in)
                  )
                end
              end
            end

          [signed_out, signed_in]
        end

      quote do
        use unquote(conn_case), async: true

        @endpoint unquote(endpoint)

        @doc false
        def __lagrange_underivable__, do: unquote(Macro.escape(underivable))

        unquote_splicing(List.flatten(tests))
      end
    end

    @doc false
    @spec plan(module(), [term()]) ::
            {[{String.t(), :redirects | :mounts}], [{String.t(), String.t()}]}
    def plan(router, requires) do
      results =
        for %{metadata: %{phoenix_live_view: {_view, _action, _opts, session}}, path: path} <-
              Phoenix.Router.routes(router) do
          guarded? = Enum.any?(hooks(session), &(&1 in requires))
          params? = String.contains?(path, ":")

          cond do
            guarded? and params? -> {{path, :redirects}, [{path, "signed in: " <> @param_reason}]}
            guarded? -> {{path, :redirects}, []}
            params? -> {nil, [{path, "a public route with " <> @param_reason}]}
            true -> {{path, :mounts}, []}
          end
        end

      {for({example, _} <- results, example, do: example),
       for({_, entries} <- results, entry <- entries, do: entry)}
    end

    defp hooks(%{extra: %{on_mount: hooks}}), do: Enum.map(hooks, & &1.id)
    defp hooks(_session), do: []

    @doc false
    @spec run(Plug.Conn.t(), module(), String.t(), :redirects | :mounts | :admitted, String.t()) ::
            :ok
    def run(conn, endpoint, path, kind, sign_in) do
      conn = Phoenix.ConnTest.dispatch(conn, endpoint, :get, fill(path))

      case kind do
        :redirects ->
          location = conn |> Plug.Conn.get_resp_header("location") |> List.first()

          unless conn.status in [302, 303] and location == sign_in,
            do:
              raise(ExUnit.AssertionError,
                message:
                  "#{path} signed out: expected a redirect to #{sign_in}, got #{conn.status} #{inspect(location)}"
              )

        :admitted ->
          location = conn |> Plug.Conn.get_resp_header("location") |> List.first()

          unless conn.status == 200 or (conn.status in [301, 302, 303] and location != sign_in),
            do:
              raise(ExUnit.AssertionError,
                message:
                  "#{path} signed in: expected the route to admit, got #{conn.status} #{inspect(location)}"
              )

        :mounts ->
          unless conn.status == 200,
            do:
              raise(ExUnit.AssertionError,
                message: "#{path}: expected the route to mount, got #{conn.status}"
              )
      end

      :ok
    end

    defp fill(path) do
      path
      |> String.split("/")
      |> Enum.map_join("/", fn
        ":" <> _ -> Ash.UUID.generate()
        segment -> segment
      end)
    end
  end
end
