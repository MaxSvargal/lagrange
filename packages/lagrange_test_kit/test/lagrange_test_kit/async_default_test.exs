defmodule LagrangeTestKit.AsyncDefaultTest.DataCase do
  use LagrangeTestKit.DataCase
end

defmodule LagrangeTestKit.AsyncDefaultTest.ConnCase do
  use LagrangeTestKit.ConnCase, endpoint: KitTest.Endpoint
end

defmodule LagrangeTestKit.AsyncDefaultTest.OwnUsingCase do
  use LagrangeTestKit.DataCase, imports: false

  using do
    quote do
      import LagrangeTestKit.Config, only: [with_config: 2]
    end
  end
end

defmodule LagrangeTestKit.AsyncDefaultTest do
  use ExUnit.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  @cases [
    LagrangeTestKit.AsyncDefaultTest.DataCase,
    LagrangeTestKit.AsyncDefaultTest.ConnCase,
    LagrangeTestKit.AsyncDefaultTest.OwnUsingCase
  ]

  setup do
    with_env(%{"LAGRANGE_TEST_ASYNC_DEFAULT" => "on"})
  end

  defp config(case, opts, body \\ "") do
    module = Module.concat(__MODULE__, "M#{System.unique_integer([:positive])}")

    [{^module, _}] =
      Code.compile_string("""
      defmodule #{inspect(module)} do
        use #{inspect(case)}, #{opts}register: false
        #{body}
        test "runs", do: :ok
      end
      """)

    module.__ex_unit__(:config)
  end

  @tag scenario: "testing/FR-1098/S1"
  test "a module that says nothing about async runs async, under each kit case" do
    for case <- @cases, do: assert(%{async?: true} = config(case, ""), inspect(case))
  end

  test "the default stays serial while the switch is off" do
    with_env(%{"LAGRANGE_TEST_ASYNC_DEFAULT" => nil})
    assert %{async?: false} = config(hd(@cases), "")
  end

  @tag scenario: "testing/FR-1098/S2"
  test "an opt-out with a reason is serial" do
    for case <- @cases do
      assert %{async?: false} = config(case, ~s(async: false, reason: "writes a fixed path", ))
    end
  end

  @tag scenario: "testing/FR-1098/S4"
  test "a serial tag wins over the default and over async: true" do
    for case <- @cases, opts <- ["", "async: true, "] do
      assert %{async?: false} = config(case, opts, "@moduletag :machine_global")
    end

    assert %{async?: true} = config(hd(@cases), "", "@moduletag :integration_docker")
  end
end
