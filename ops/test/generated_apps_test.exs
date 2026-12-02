defmodule Ops.GeneratedAppsTest do
  use ExUnit.Case, async: true

  @dependency """
      warning: variable "x" is unused (if the variable is not meant to be used, prefix it with an underscore)
      │
    3 │   def f(x), do: 1
      │         ~
      │
      └─ deps/foo/lib/foo.ex:3:9: Foo.f/1

  """

  @generator """
  ==> shop
  Compiling 9 files (.ex)
      warning: function value/3 is unused
      │
   12 │   defp value(form, field, record), do: form[field] || Map.get(record, field)
      │        ~
      │
      └─ lib/shop_web/forms/edit_task.ex:12:8: ShopWeb.Forms.EditTask (module)

  Compilation failed due to warnings while using the --warnings-as-errors option
  """

  @tag scenario: "platform/FR-233/S3"
  test "a generator warning fails naming the plan, its file and line, not the dependency" do
    output = @dependency <> @generator

    assert Ops.GeneratedApps.warnings(output, "shop") == [
             {"lib/shop_web/forms/edit_task.ex", 12, "function value/3 is unused"}
           ]

    error =
      assert_raise Mix.Error, fn -> Ops.GeneratedApps.verdict!("accounts", "shop", output) end

    assert error.message =~ "accounts"
    assert error.message =~ "lib/shop_web/forms/edit_task.ex:12"
    refute error.message =~ "deps/foo"
  end

  @tag scenario: "platform/FR-233/S4"
  test "a warning only from a dependency passes and is printed" do
    assert Ops.GeneratedApps.warnings(@dependency, "shop") == []
    assert Ops.GeneratedApps.verdict!("accounts", "shop", @dependency) == :ok
    assert_received {:mix_shell, :info, [printed]}
    assert printed =~ "deps/foo/lib/foo.ex"
  end

  test "a dependency's own lib/ path under its section header is the dependency's" do
    output = "==> foo\n" <> String.replace(@dependency, "deps/foo/lib/foo.ex", "lib/foo.ex")

    assert Ops.GeneratedApps.warnings(output, "shop") == []
  end
end
