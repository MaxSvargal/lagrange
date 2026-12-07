defmodule LagrangePayments.SlimTest do
  use ExUnit.Case, async: true

  @lib Path.expand("../../lib", __DIR__)
  @own ~w(lagrange_payments.ex lagrange_payments/remote_ip.ex mix/tasks/lagrange_payments.install.ex)
  @alias_forms [:@, :defdelegate, :alias]

  defp package(name), do: Module.concat(["PaymentProviders" | name])
  defp old(name), do: Module.concat(["LagrangePayments" | name])

  defp body({:defmodule, _, [_name, [do: {:__block__, _, forms}]]}), do: forms
  defp body({:defmodule, _, [_name, [do: form]]}), do: [form]

  defp delegation_only?(path) do
    path
    |> File.read!()
    |> Code.string_to_quoted!()
    |> body()
    |> Enum.all?(&(elem(&1, 0) in @alias_forms))
  end

  @tag scenario: "billing/FR-1955/S1"
  test "the Stripe client runs from the package through its alias" do
    stripe = package(~w(Providers Stripe))
    assert Code.ensure_loaded?(stripe), "#{inspect(stripe)} is not loaded"

    for fun <- [:id, :name, :hosts, :secrets, :currencies, :refused_status] do
      assert apply(old(~w(Providers Stripe)), fun, []) == apply(stripe, fun, [])
    end

    {:docs_v1, _, _, _, _, _, docs} = Code.fetch_docs(old(~w(Providers Stripe)))
    assert docs != []
  end

  @tag scenario: "billing/FR-1955/S2"
  test "lib holds the application module, remote_ip.ex, the install task and delegating aliases only" do
    files =
      for path <- Path.wildcard(Path.join(@lib, "**/*.ex")), do: Path.relative_to(path, @lib)

    assert Enum.all?(@own, &(&1 in files))

    copies = for file <- files -- @own, not delegation_only?(Path.join(@lib, file)), do: file
    assert copies == []
  end

  defp compile(source) do
    Code.with_diagnostics(fn -> Code.compile_string(source) end)
  end

  defp purge(modules) do
    for {module, _} <- modules do
      :code.purge(module)
      :code.delete(module)
    end
  end

  @tag scenario: "billing/FR-1956/S1"
  test "a caller of an old module compiles with a warning naming the package and the end date" do
    {modules, diagnostics} =
      compile("""
      defmodule LagrangePayments.SlimTest.OldCaller do
        def price, do: LagrangePayments.Money.to_decimal_string(1050, "RUB")
      end
      """)

    messages = for %{severity: :warning, message: message} <- diagnostics, do: message
    assert Enum.any?(messages, &(&1 =~ "PaymentProviders.Money" and &1 =~ "2027-03-01"))

    [{caller, _}] = modules

    assert caller.price() ==
             PaymentProviders.Money.to_decimal_string(1050, "RUB")

    purge(modules)
  end

  @tag scenario: "billing/FR-1956/S2"
  test "a provider on the old behaviour compiles with no missing-callback warning" do
    callbacks =
      for {name, arity} <- PaymentProviders.Provider.behaviour_info(:callbacks),
          {name, arity} not in PaymentProviders.Provider.behaviour_info(:optional_callbacks) do
        args = Enum.map_join(1..arity//1, ", ", &"_arg#{&1}")
        "  @impl true\n  def #{name}(#{args}), do: nil\n"
      end

    {modules, diagnostics} =
      compile("""
      defmodule LagrangePayments.SlimTest.OldProvider do
        @behaviour LagrangePayments.Provider
      #{callbacks}
      end
      """)

    assert [_ | _] = callbacks
    assert diagnostics == []
    purge(modules)
  end
end
