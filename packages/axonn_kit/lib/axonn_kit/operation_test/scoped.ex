defmodule AxonnKit.OperationTest.Scoped do
  @moduledoc """
  The test an operation on an `account` or `organization` entity is generated
  with: a signed-in person's submission saves, a blank required input is
  refused, and another account's or another organization's row is beyond its
  reach (`design/FR-336`, `design/FR-337`).
  """

  @doc "The test of `operation`, whose entity's scope is `account` or `organization`."
  def source(names, operation) do
    otp = names.web |> inspect() |> String.replace_suffix("Web", "")

    [header(), tests(operation), helpers(operation)]
    |> Enum.join("\n")
    |> String.replace("__WEB__", inspect(names.web))
    |> String.replace("__OTP__", otp)
    |> String.replace("__CAMEL__", AxonnKit.camelize(operation.slug))
    |> String.replace("__RESOURCE__", inspect(operation.resource))
    |> String.replace("__REPO__", inspect(names.repo))
    |> String.replace("__INPUTS__", inspect(operation.inputs))
    |> String.replace("__PAGE__", operation.page)
    |> String.replace("__SLUG__", operation.slug)
    |> String.replace("__OWNER__", owner(operation))
    |> String.replace("__OTHER__", other(operation))
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end

  defp owner(%{scope: "organization"}), do: "organization"
  defp owner(%{scope: "account"}), do: "account"

  defp other(%{scope: "organization"}), do: "another organization"
  defp other(%{scope: "account"}), do: "another account"

  defp header do
    ~S'''
    defmodule __WEB__.Operations.__CAMEL__Test do
      use ExUnit.Case, async: false

      import PhoenixTest

      alias __RESOURCE__, as: Entity
      alias __WEB__.Samples

      @inputs __INPUTS__
      @page "__PAGE__"

      setup do
        :ok = Ecto.Adapters.SQL.Sandbox.checkout(__REPO__)
        Ecto.Adapters.SQL.Sandbox.mode(__REPO__, {:shared, self()})
      end
    '''
  end

  defp tests(%{kind: :create}) do
    ~S'''
      test "submitted with every input filled, it saves a row for the person's __OWNER__" do
        {session, who} = signed_in()

        session
        |> visit(@page)
        |> within("#__SLUG__", &(&1 |> fill(filled()) |> submit_form()))
        |> refute_has("[data-generated=errors]")

        assert Enum.any?(rows(who), &has?(&1, filled()))
      end

      test "submitted with each required input blank, it is refused on the page and saves nothing" do
        for input <- @inputs, Samples.required?(Entity, String.to_existing_atom(input)) do
          {session, who} = signed_in()

          session
          |> visit(@page)
          |> within("#__SLUG__", &(&1 |> fill(Map.put(filled(), input, "")) |> submit_form()))
          |> assert_path(@page)
          |> assert_has("[data-generated=errors]")

          assert rows(who) == [], "a blank #{input} was saved"
        end
      end

      test "a row one person saves is not shown to __OTHER__" do
        {session, _who} = signed_in()
        within(visit(session, @page), "#__SLUG__", &(&1 |> fill(filled()) |> submit_form()))

        {_other_session, other} = signed_in()
        assert rows(other) == []
      end
    '''
  end

  defp tests(%{kind: :update}) do
    ~S'''
      test "submitted with every input filled, it changes the __OWNER__'s row" do
        {session, who} = signed_in()
        own = own!(who)

        session
        |> visit(@page)
        |> within("#__SLUG__-#{own.id}", &(&1 |> fill(changed()) |> submit_form()))
        |> refute_has("[data-generated=errors]")

        assert has?(reload(own), changed())
      end

      test "submitted with each required input blank, it is refused and changes nothing" do
        for input <- @inputs, Samples.required?(Entity, String.to_existing_atom(input)) do
          {session, who} = signed_in()
          own = own!(who)

          session
          |> visit(@page)
          |> within("#__SLUG__-#{own.id}", &(&1 |> fill(Map.put(changed(), input, "")) |> submit_form()))
          |> assert_path(@page)
          |> assert_has("[data-generated=errors]")

          assert Map.take(reload(own), fields()) == Map.take(own, fields()),
                 "a blank #{input} changed the row"
        end
      end

      test "aimed at __OTHER__'s row, it changes nothing" do
        {_session, who} = signed_in()
        {_other_session, other} = signed_in()
        theirs = own!(other)

        assert {:refused, _} =
                 __WEB__.Operations.run(:__SLUG__, Map.put(changed(), "id", theirs.id), who)

        assert Map.take(reload(theirs), fields()) == Map.take(theirs, fields())
      end
    '''
  end

  defp tests(%{kind: :delete}) do
    ~S'''
      test "submitted, it removes the __OWNER__'s row" do
        {session, who} = signed_in()
        own = own!(who)

        session |> visit(@page) |> within("#__SLUG__-#{own.id}", &submit_form/1)

        assert {:error, _gone} = Ash.get(Entity, own.id, authorize?: false, tenant: tenant(own))
      end

      test "aimed at __OTHER__'s row, it removes nothing" do
        {_session, who} = signed_in()
        {_other_session, other} = signed_in()
        theirs = own!(other)

        assert {:refused, _} = __WEB__.Operations.run(:__SLUG__, %{"id" => theirs.id}, who)
        assert {:ok, _kept} = Ash.get(Entity, theirs.id, authorize?: false, tenant: tenant(theirs))
      end
    '''
  end

  defp helpers(%{kind: kind, scope: scope}) do
    [
      signing_in(),
      scoped(scope),
      if(kind == :create, do: filled(), else: ""),
      if(kind in [:create, :update], do: entering(), else: ""),
      if(kind == :update, do: changing(), else: ""),
      if(kind in [:update, :delete], do: own_row(scope), else: ""),
      "end\n"
    ]
    |> Enum.join()
  end

  defp signing_in do
    ~S'''

      defp signed_in do
        email = "person-#{System.unique_integer([:positive])}@example.com"
        password = Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)

        session =
          Phoenix.ConnTest.build_conn()
          |> visit("/sign-up")
          |> within("form#sign-up", fn form ->
            form
            |> fill_in("Email", with: email)
            |> fill_in("Password", with: password)
            |> click_button("Sign up")
          end)

        user = Ash.get!(__OTP__.Accounts.User, [email: email], authorize?: false)
        {session, __WEB__.Who.for_user(user)}
      end

      defp submit_form(session), do: click_button(session, "button", "")
    '''
  end

  defp scoped("organization") do
    ~S'''

      defp scope(who), do: [actor: who.user, tenant: who.organization_id]

      defp rows(who), do: Ash.read!(Entity, scope(who))

      defp tenant(row), do: row.organization_id
    '''
  end

  defp scoped("account") do
    ~S'''

      defp rows(who), do: Ash.read!(Entity, actor: who.user)

      defp tenant(_row), do: nil
    '''
  end

  defp filled do
    ~S'''

      defp filled, do: Map.new(@inputs, &{&1, Samples.form_value(Entity, String.to_existing_atom(&1))})
    '''
  end

  defp entering do
    ~S'''

      defp fill(session, values) do
        Enum.reduce(values, session, fn {input, value}, session ->
          fill_in(session, input |> String.replace("_", " ") |> String.capitalize(), with: value)
        end)
      end

      defp has?(row, values) do
        Enum.all?(values, fn {input, value} ->
          to_string(Map.get(row, String.to_existing_atom(input))) == value
        end)
      end
    '''
  end

  defp changing do
    ~S'''

      defp fields, do: Enum.map(@inputs, &String.to_existing_atom/1)

      defp changed do
        Map.new(@inputs, fn input ->
          case Samples.form_value(Entity, String.to_existing_atom(input)) do
            "Sample" -> {input, "Changed #{input}"}
            value -> {input, value}
          end
        end)
      end

      defp reload(row), do: Ash.get!(Entity, row.id, authorize?: false, tenant: tenant(row))
    '''
  end

  defp own_row("organization") do
    ~S'''

      defp own!(who) do
        Ash.Seed.seed!(Entity, Samples.required(Entity), tenant: who.organization_id)
      end
    '''
  end

  defp own_row("account") do
    ~S'''

      defp own!(who) do
        Ash.Seed.seed!(Entity, Map.put(Samples.required(Entity), :user_id, who.user.id))
      end
    '''
  end
end
