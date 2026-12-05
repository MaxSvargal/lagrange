if Mix.env() == :test do
  defmodule Lagrange.Examples.Routes do
    use Boundary, top_level?: true, check: [in: false, out: false]

    @moduledoc """
    `use Lagrange.Examples.Routes, router: R, endpoint: E, case: C, role: role, requires: hooks, sign_in: path`
    derives, for every live route of `R`, a signed-out visit and a signed-in
    mount (`verification/FR-060`). `C` is the app's conn case. A signed-in visit
    calls `sign_in_as: {Module, :function}` with the conn and `role`, which
    answers `{conn, tenant}` or the conn alone; a product names it once in
    `config :lagrange_test_kit_web, sign_in_as:`, else its `sign_in:` serves. While
    neither is set the example carries the tag `signed_in: role`, for `C` to act
    on. A route whose `live_session` mounts one of `requires` (`{module, arg}` `on_mount` hooks) redirects signed out to
    `sign_in` and mounts signed in; any other route is public and mounts.
    Path parameters are filled with fresh ids for a signed-out visit.

    `records: [id: {Module, :function}]` names, for a path parameter, a function
    that makes a record in the tenant it is given and answers its id. A guarded
    route whose every parameter is named gets a signed-in visit to a record of
    the signed-in tenant, and one to a record of a second sign-in's tenant, which
    must answer not found. Any other route with a path parameter is listed by
    `__lagrange_underivable__/0`, as is every path in `fixtures:` (a screen whose table a test creates), and every route `only:` or
    `except:` leaves out, each a list of paths or `live_session` names. A
    signed-in visit passes when it answers 200 or redirects to a path in
    `admitted:`; any other redirect fails naming the route and where it went.

    `roles: [kind, ...]` (the product module's actor kinds) adds, for every
    derived route a signed-in visit reaches, one visit per kind, signed in
    through `sign_in_as:` with the kind (`verification/FR-1590`). The access
    matrix file, `matrix:` (default `test/access.matrix`), holds one row per
    route and kind, `route:/path  kind  -  allow|refuse`. An `allow` row
    expects the route to mount as for `admitted:`; a `refuse` row expects a
    redirect to a path in `refused:`, or a 403 or 404 answer, and a mount
    or any other redirect fails naming the route and the kind. A route with
    no row for a kind fails naming both. `mix lagrange.examples.write` writes
    the rows from what each visit answers, under the matrix's loosening
    rule: a row turns from `refuse` to `allow` only with `--change <id>`.

    A `use` that derives no example does not compile.
    """
    @moduledoc tier: :extension

    @param_reason "a path parameter names no record: records: names no maker for it"

    defmacro __using__(opts) do
      router = Macro.expand(Keyword.fetch!(opts, :router), __CALLER__)
      endpoint = Macro.expand(Keyword.fetch!(opts, :endpoint), __CALLER__)
      conn_case = Macro.expand(Keyword.fetch!(opts, :case), __CALLER__)
      filters = for key <- [:only, :except], do: {key, literal(opts, key, __CALLER__)}
      fixtures = Keyword.get(opts, :fixtures, [])

      suite = %{
        router: inspect(router),
        role: literal(opts, :role, __CALLER__),
        sign_in: Keyword.fetch!(opts, :sign_in),
        sign_in_as:
          literal(opts, :sign_in_as, __CALLER__) || Lagrange.TestKit.SignIn.sign_in_as(),
        admitted: literal(opts, :admitted, __CALLER__) || [],
        records: literal(opts, :records, __CALLER__) || [],
        roles: literal(opts, :roles, __CALLER__) || [],
        refused: literal(opts, :refused, __CALLER__) || [],
        matrix: Keyword.get(opts, :matrix, "test/access.matrix")
      }

      if suite.records != [] and is_nil(suite.sign_in_as),
        do: refuse!("records: needs sign_in_as:, whose answer names the tenant", __CALLER__)

      if suite.roles != [] and is_nil(suite.sign_in_as),
        do: refuse!("roles: needs sign_in_as:, which signs each kind in", __CALLER__)

      requires = literal(opts, :requires, __CALLER__) || []
      {examples, underivable} = plan(router, requires, filters, Keyword.keys(suite.records))
      if examples == [], do: refuse!(nothing(router, filters), __CALLER__)

      underivable =
        underivable ++
          for path <- fixtures,
              do: {path, "signed in: its table exists only inside the test that uses it"}

      tests =
        for {path, kind} <- examples,
            visit <- visits(kind, path in fixtures) ++ roles(kind, path in fixtures, suite.roles),
            do: example(visit, path, suite)

      case_opts = [async: true] ++ Keyword.take(opts, [:register])

      quote do
        use unquote(conn_case), unquote(case_opts)

        @endpoint unquote(endpoint)

        @doc false
        def __lagrange_underivable__, do: unquote(Macro.escape(underivable))

        unquote_splicing(tests)
      end
    end

    defp visits(:mounts, _fixture?), do: [:mounts]
    defp visits(:redirects, _fixture?), do: [:redirects]
    defp visits(_signed_in, true), do: [:redirects]
    defp visits(:mounts_signed_in, false), do: [:redirects, :admitted]
    defp visits(:shows_a_record, false), do: [:redirects, :admitted, :not_found]

    defp roles(kind, false, roles) when kind in [:mounts, :mounts_signed_in, :shows_a_record],
      do: for(role <- roles, do: {:role, role})

    defp roles(_kind, _fixture?, _roles), do: []

    defp example(visit, path, suite) do
      {name, scenario, subject} = named(visit)
      tag? = visit == :admitted and is_nil(suite.sign_in_as)

      quote do
        @tag scenario: unquote(scenario)
        @tag subject: unquote("#{suite.router}#{path}/#{subject}")
        unquote(if tag?, do: quote(do: @tag(signed_in: unquote(Macro.escape(suite.role)))))

        test unquote("#{path} #{name}"), %{conn: conn} do
          Lagrange.Examples.Routes.run(
            unquote(visit),
            conn,
            @endpoint,
            unquote(path),
            unquote(Macro.escape(suite))
          )
        end
      end
    end

    defp named(:mounts), do: {"signed out", nil, "signed_out"}
    defp named(:redirects), do: {"signed out", "verification/FR-060/S1", "signed_out"}
    defp named(:admitted), do: {"signed in", nil, "signed_in"}
    defp named({:role, kind}), do: {"as #{inspect(kind)}", nil, "role/#{kind}"}

    defp named(:not_found),
      do: {"with another tenant's record", "verification/FR-060/S2", "other_tenant"}

    defp literal(opts, key, caller) do
      with {:ok, ast} <- Keyword.fetch(opts, key),
           do: Lagrange.Examples.Literal.value(ast, caller),
           else: (:error -> nil)
    end

    defp nothing(router, filters) do
      given = for {key, names} <- filters, names, do: "#{key}: #{inspect(names)}"

      "derives no example from #{inspect(router)}" <>
        if(given == [], do: "", else: " with " <> Enum.join(given, ", "))
    end

    defp refuse!(reason, caller) do
      raise CompileError,
        file: caller.file,
        line: caller.line,
        description: "use Lagrange.Examples.Routes " <> reason
    end

    @doc false
    @spec plan(module(), [term()], keyword(), [atom()]) ::
            {[{String.t(), :mounts | :redirects | :mounts_signed_in | :shows_a_record}],
             [{String.t(), String.t()}]}
    def plan(router, requires, filters, records) do
      results =
        for %{metadata: %{phoenix_live_view: {_view, _action, _opts, session}}, path: path} <-
              Phoenix.Router.routes(router) do
          guarded? = Enum.any?(hooks(session), &(&1 in requires))
          params = params(path)
          left_out = left_out([path, session.name], filters)

          cond do
            left_out ->
              {nil, [{path, left_out}]}

            not guarded? and params != [] ->
              {nil, [{path, "a public route with " <> @param_reason}]}

            not guarded? ->
              {{path, :mounts}, []}

            params == [] ->
              {{path, :mounts_signed_in}, []}

            Enum.all?(params, &named?(&1, records)) ->
              {{path, :shows_a_record}, []}

            true ->
              {{path, :redirects}, [{path, "signed in: " <> @param_reason}]}
          end
        end

      {for({example, _} <- results, example, do: example),
       for({_, entries} <- results, entry <- entries, do: entry)}
    end

    defp params(path), do: for(":" <> param <- String.split(path, "/"), do: param)
    defp named?(param, records), do: param in Enum.map(records, &Atom.to_string/1)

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
            :mounts | :redirects | :admitted | :not_found | {:role, atom()},
            Plug.Conn.t(),
            module(),
            String.t(),
            map()
          ) :: :ok
    def run(:mounts, conn, endpoint, path, _suite) do
      case visit(conn, endpoint, fresh(path)) do
        {200, _location} -> :ok
        {status, _location} -> fail("#{path}: expected the route to mount, got #{status}")
      end
    end

    def run(:redirects, conn, endpoint, path, %{sign_in: sign_in}) do
      case visit(conn, endpoint, fresh(path)) do
        {status, ^sign_in} when status in [302, 303] ->
          :ok

        answer ->
          fail("#{path} signed out: expected a redirect to #{sign_in}, got #{got(answer)}")
      end
    end

    def run(:admitted, conn, endpoint, path, suite) do
      {conn, tenant} = signed_in(conn, suite)
      {status, location} = answer = visit(conn, endpoint, filled(path, suite, tenant))

      if status == 200 or (status in 301..303 and location in suite.admitted),
        do: :ok,
        else:
          fail(
            "#{path} signed in: expected it to mount or to redirect to one of " <>
              "#{inspect(suite.admitted)}, got #{got(answer)}"
          )
    end

    def run(:not_found, conn, endpoint, path, suite) do
      {conn, own} = signed_in(conn, suite)
      {_conn, other} = signed_in(Phoenix.ConnTest.build_conn(), suite)

      if own == other,
        do: fail("#{path}: sign_in_as: answered one tenant twice, so no record is another's")

      case visit(conn, endpoint, filled(path, suite, other)) do
        {404, _location} ->
          :ok

        answer ->
          fail("#{path} with another tenant's record: expected not found, got #{got(answer)}")
      end
    end

    def run({:role, kind}, conn, endpoint, path, suite) do
      {conn, tenant} = signed_in(conn, %{suite | role: kind})
      answer = visit(conn, endpoint, role_path(path, suite, tenant))
      named = "#{path} as #{inspect(kind)}"
      key = Enum.join(["route:" <> path, to_string(kind), "-"], "\t")
      decided = decided(answer, suite)

      cond do
        write?() ->
          written(suite.matrix, key, named, decided, answer)

        true ->
          case row(suite.matrix, key) do
            nil ->
              fail(
                "#{named}: no row `#{String.replace(key, "\t", " ")}` in #{suite.matrix}; " <>
                  "the visit answers #{got(answer)} (write it with mix lagrange.examples.write)"
              )

            decision when decision == decided ->
              :ok

            "refuse" when decided == "allow" ->
              fail(
                "#{named}: its matrix row refuses this kind, yet the route mounted (#{got(answer)})"
              )

            "refuse" ->
              fail(
                "#{named}: expected a refusal, a redirect to one of #{inspect(suite.refused)} " <>
                  "or a 403 or 404 answer, got #{got(answer)}"
              )

            "allow" ->
              fail(
                "#{named}: its matrix row allows this kind, expected it to mount or to redirect " <>
                  "to one of #{inspect(suite.admitted)}, got #{got(answer)}"
              )
          end
      end
    end

    defp role_path(path, suite, tenant),
      do: if(params(path) == [], do: path, else: filled(path, suite, tenant))

    # What a visit answered, as a matrix decision: nil when it is neither.
    defp decided({200, _location}, _suite), do: "allow"
    defp decided({status, _location}, _suite) when status in [403, 404], do: "refuse"

    defp decided({status, location}, suite) when status in 301..303 do
      cond do
        location in suite.admitted -> "allow"
        location in suite.refused -> "refuse"
        true -> nil
      end
    end

    defp decided(_answer, _suite), do: nil

    defp row(path, key) do
      Enum.find_value(Lagrange.Examples.Matrix.read(path), &(&1.key == key && &1.decision))
    end

    defp written(_matrix, _key, named, nil, answer),
      do: fail("#{named}: neither mounted nor refused, so no row is written; got #{got(answer)}")

    defp written(matrix, key, named, decided, _answer) do
      case Lagrange.Examples.Matrix.write_rows(
             matrix,
             key,
             [{key, String.to_existing_atom(decided), named}],
             change: Lagrange.Env.get("LAGRANGE_EXAMPLES_CHANGE")
           ) do
        [] -> :ok
        failures -> fail(Enum.join(failures, "\n"))
      end
    end

    defp write?, do: Lagrange.Env.get("LAGRANGE_EXAMPLES_WRITE") in ["1", "true"]

    defp signed_in(conn, %{sign_in_as: nil}), do: {conn, nil}

    defp signed_in(conn, %{sign_in_as: sign_in_as, role: role}),
      do: Lagrange.TestKit.SignIn.run_as(sign_in_as, conn, role)

    defp visit(conn, endpoint, path) do
      conn = Phoenix.ConnTest.dispatch(conn, endpoint, :get, path)
      {conn.status, conn |> Plug.Conn.get_resp_header("location") |> List.first()}
    rescue
      error ->
        if Plug.Exception.status(error) == 404,
          do: {404, nil},
          else: reraise(error, __STACKTRACE__)
    end

    defp got({status, nil}), do: "#{status}"
    defp got({status, location}), do: "#{status} #{inspect(location)}"

    defp fail(message), do: raise(ExUnit.AssertionError, message: message)

    defp fresh(path), do: fill(path, fn _param -> Ash.UUID.generate() end)

    defp filled(path, %{records: records}, tenant) do
      fill(path, fn param ->
        {_param, {module, function}} =
          Enum.find(records, fn {name, _maker} -> Atom.to_string(name) == param end)

        apply(module, function, [tenant])
      end)
    end

    defp fill(path, value) do
      path
      |> String.split("/")
      |> Enum.map_join("/", fn
        ":" <> param -> to_string(value.(param))
        segment -> segment
      end)
    end
  end
end
