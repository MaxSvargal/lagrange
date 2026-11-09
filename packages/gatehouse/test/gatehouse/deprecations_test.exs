defmodule Gatehouse.DeprecationsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Deprecations

  @today ~D[2026-10-29]

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @tag subject: "testing/FR-300/S1"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a deprecation past its removal date is reported by its function", %{tmp_dir: dir} do
    put(dir, "packages/p/lib/old.ex", """
    defmodule Old do
      @doc "Kept."
      @deprecated "Use New.call/1. Removed after 2026-10-01."
      def call(arg), do: arg

      @deprecated "Use New.later/0. Removed after 2026-12-31."
      def later, do: :ok

      defmodule Inner do
        @doc deprecated: "Use New.inner/0. Removed after 2026-10-20."
        def inner, do: :ok
      end
    end
    """)

    assert [call, inner] = Deprecations.findings(dir, @today, nil)
    assert call.file == "packages/p/lib/old.ex"
    assert call.line == 3
    assert call.message =~ "Old.call/1 was due for removal on 2026-10-01, 28 days ago"
    refute call.blocking
    assert inner.message =~ "Old.Inner.inner/0 was due for removal on 2026-10-20, 9 days ago"
  end

  @tag subject: "testing/FR-300/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a deprecation with no removal date is reported", %{tmp_dir: dir} do
    put(dir, "packages/p/lib/dateless.ex", """
    defmodule Dateless do
      @moduledoc deprecated: "Use Fresh."
      @moduledoc false

      for name <- [:a, :b] do
        @deprecated "Use Fresh.\#{name}/0."
        defdelegate unquote(name)(), to: Fresh
      end
    end
    """)

    assert [module, generated] = Deprecations.findings(dir, @today, nil)
    assert module.message =~ "Dateless names no removal date"
    assert generated.message =~ "Dateless names no removal date"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "one more than fail_after days past its date blocks", %{tmp_dir: dir} do
    put(dir, "packages/p/lib/late.ex", """
    defmodule Late do
      @deprecated "Removed after 2026-09-28."
      def a, do: 1

      @deprecated "Removed after 2026-09-29."
      def b, do: 2
    end
    """)

    assert [a, b] = Deprecations.findings(dir, @today, 30)
    assert a.blocking
    refute b.blocking
  end
end
