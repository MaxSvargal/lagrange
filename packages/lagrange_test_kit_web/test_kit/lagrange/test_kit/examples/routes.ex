if Mix.env() == :test do
  defmodule Lagrange.Examples.Routes do
    use Boundary, top_level?: true, check: [in: false, out: false]

    @moduledoc """
    `use Lagrange.Examples.Routes, router: R, endpoint: E, case: C, role: role, requires: hooks, sign_in: path`
    derives, for every live route of `R`, a signed-out visit and a signed-in
    mount (`verification/FR-060`). `C` is the app's conn case. A signed-in visit
    calls `sign_in_as: {Module, :function}` with the conn and `role`, which
    answers `{conn, tenant}`; a product names it once in `config
    :lagrange_test_kit_web, sign_in_as:`. While it is unset the example carries
    the tag `signed_in: role`, for `C` to act on. A route whose `live_session` mounts one
    of `requires` (`{module, arg}` `on_mount` hooks) redirects signed out to
    `sign_in` and mounts signed in; any other route is public and mounts.
    Path parameters are filled with fresh ids for a signed-out visit. A route
    with a path parameter has no signed-in mount, and no route has an
    other-tenant case: no live view declares a `@resource` to build a record
    from. Each is listed by `__lagrange_underivable__/0`, as is every path in
    `fixtures:` (a screen whose table a test creates), and every route `only:` or
    `except:` leaves out, each a list of paths or `live_session` names. A
    signed-in visit passes when it answers 200 or redirects to a path in
    `admitted:`; any other redirect fails naming the route and where it went. A
    `use` that derives no example does not compile.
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
      sign_in_as = sign_in_as(opts, __CALLER__)

      filters = [
        only: literal(opts, :only, __CALLER__),
        except: literal(opts, :except, __CALLER__)
      ]

      admitted = literal(opts, :admitted, __CALLER__) || []
      {examples, underivable} = plan(router, requires, filters)

      underivable =
        underivable ++
          for path <- fixtures,
              do: {path, "signed in: its table exists only inside the test that uses it"}

      if examples == [], do: derives_nothing!(router, filters, __CALLER__)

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
                unquote(if is_nil(sign_in_as), do: quote(do: @tag(signed_in: unquote(role))))

                test unquote("#{path} signed in"), %{conn: conn} do
                  {conn, _tenant} =
                    Lagrange.Examples.Routes.signed_in(conn, unquote(sign_in_as), unquote(role))

                  Lagrange.Examples.Routes.run(
                    conn,
                    @endpoint,
                    unquote(path),
                    {:admitted, unquote(admitted)},
                    unquote(sign_in)
                  )
                end
              end
            end

          [signed_out, signed_in]
        end

      case_opts = [async: true] ++ Keyword.take(opts, [:register])

      quote do
        use unquote(conn_case), unquote(case_opts)

        @endpoint unquote(endpoint)

        @doc false
        def __lagrange_underivable__, do: unquote(Macro.escape(underivable))

        unquote_splicing(List.flatten(tests))
      end
    end

    defp sign_in_as(opts, caller),
      do: literal(opts, :sign_in_as, caller) || Lagrange.TestKit.SignIn.sign_in_as()

    defp literal(opts, key, caller) do
      with {:ok, ast} <- Keyword.fetch(opts, key),
           do: Lagrange.Examples.Literal.value(ast, caller),
           else: (:error -> nil)
    end

    defp derives_nothing!(router, filters, caller) do
      given = for {key, names} <- filters, names, do: "#{key}: #{inspect(names)}"

      raise CompileError,
        file: caller.file,
        line: caller.line,
        description:
          "use Lagrange.Examples.Routes derives no example from #{inspect(router)}" <>
            if(given == [], do: "", else: " with " <> Enum.join(given, ", "))
    end

    @doc false
    @spec signed_in(Plug.Conn.t(), {module(), atom()} | nil, term()) :: {Plug.Conn.t(), term()}
    def signed_in(conn, nil, _role), do: {conn, nil}
    def signed_in(conn, {module, function}, role), do: apply(module, function, [conn, role])

    @doc false
    @spec plan(module(), [term()], keyword()) ::
            {[{String.t(), :redirects | :mounts}], [{String.t(), String.t()}]}
    def plan(router, requires, filters \\ []) do
      results =
        for %{metadata: %{phoenix_live_view: {_view, _action, _opts, session}}, path: path} <-
              Phoenix.Router.routes(router) do
          guarded? = Enum.any?(hooks(session), &(&1 in requires))
          params? = String.contains?(path, ":")
          left_out = left_out([path, session.name], filters)

          cond do
            left_out -> {nil, [{path, left_out}]}
            guarded? and params? -> {{path, :redirects}, [{path, "signed in: " <> @param_reason}]}
            guarded? -> {{path, :redirects}, []}
            params? -> {nil, [{path, "a public route with " <> @param_reason}]}
            true -> {{path, :mounts}, []}
          end
        end

      {for({example, _} <- results, example, do: example),
       for({_, entries} <- results, entry <- entries, do: entry)}
    end

    defp left_out(names, filters) do
      cond do
        filters[:except] && Enum.any?(names, &(&1 in filters[:except])) ->
          "left out by except: #{inspect(filters[:except])}"

        filters[:only] && not Enum.any?(names, &(&1 in filters[:only])) ->
          "left out by only: #{inspect(filters[:only])}"

        true ->
          nil
      end
    end

    defp hooks(%{extra: %{on_mount: hooks}}), do: Enum.map(hooks, & &1.id)
    defp hooks(_session), do: []

    @doc false
    @spec run(
            Plug.Conn.t(),
            module(),
            String.t(),
            :redirects | :mounts | {:admitted, [String.t()]},
            String.t()
          ) :: :ok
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

        {:admitted, admitted} ->
          location = conn |> Plug.Conn.get_resp_header("location") |> List.first()

          unless conn.status == 200 or (conn.status in 301..303 and location in admitted),
            do:
              raise(ExUnit.AssertionError,
                message:
                  "#{path} signed in: expected it to mount or to redirect to one of " <>
                    "#{inspect(admitted)}, got #{conn.status} #{inspect(location)}"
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
