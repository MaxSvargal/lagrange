defmodule Gatehouse.UnwiredTest do
  @moduledoc "`verification/FR-12281`: the modules only tests reach, against a ceiling that only falls."
  # protects: verification/FR-12281
  use ExUnit.Case, async: true

  alias Gatehouse.Unwired

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A sample app: `Idle` is called by its test's support alone, `Channel` finds itself.
  @sources %{
    "lib/start.ex" => """
    defmodule Fr12281.Start do
      use Application
      def start(_type, _args), do: {Fr12281.Used.go(), Fr12281.Named}
    end
    """,
    "lib/used.ex" => "defmodule Fr12281.Used do\n  def go, do: go(1)\n  def go(n), do: n\nend\n",
    "lib/named.ex" => "defmodule Fr12281.Named do\n  def go, do: 1\nend\n",
    "lib/idle.ex" => """
    defmodule Fr12281.Idle do
      def go, do: __MODULE__.again()
      def again, do: __MODULE__
    end
    """,
    "lib/macros.ex" => "defmodule Fr12281.Macros do\n  defmacro one, do: 1\nend\n",
    "lib/shape.ex" => """
    defprotocol Fr12281.Shape do
      def area(shape)
    end

    defimpl Fr12281.Shape, for: Integer do
      def area(n), do: Fr12281.Shape.area(n)
    end
    """,
    "lib/task.ex" => "defmodule Mix.Tasks.Fr12281 do\n  def run(_), do: :ok\nend\n",
    "lib/channels/mail.ex" => """
    defmodule Fr12281.Mail do
      Module.register_attribute(__MODULE__, :contributes, persist: true)
      @contributes :channel
      def send, do: :ok
    end
    """,
    "test/support/caller.ex" =>
      "defmodule Fr12281.Caller do\n  def go, do: Fr12281.Idle.go()\nend\n"
  }

  setup_all do
    dir = Path.join(System.tmp_dir!(), "fr12281-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(dir) end)
    paths = for {rel, body} <- @sources, do: write(dir, rel, body)
    ebin = Path.join(dir, "ebin")
    File.mkdir_p!(ebin)
    Code.put_compiler_option(:debug_info, true)

    {:ok, _modules, _diagnostics} =
      Kernel.ParallelCompiler.compile_to_path(paths, ebin, return_diagnostics: true)

    %{app: %{dir: dir, name: "sample", beams: Path.wildcard(ebin <> "/*.beam")}}
  end

  defp write(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    path
  end

  defp check(root, app, unwired, ceiling) do
    write(root, ".gatehouse.exs", inspect(unwired: unwired))
    write(root, "test_only_modules.ceiling", ceiling)
    Unwired.check(root, [app])
  end

  @tag scenario: "verification/FR-12281/S1"
  test "a module only a test calls is over the ceiling, and named", %{tmp_dir: root, app: app} do
    assert [%{file: "test_only_modules.ceiling", message: message}] =
             check(root, app, [discovery: [:contributes]], "0\n")

    assert message =~ "1 modules only tests reach, above the ceiling 0"
    assert message =~ "Fr12281.Idle ("
    assert check(root, app, [discovery: [:contributes]], "1\n") == []
  end

  @tag scenario: "verification/FR-12281/S2"
  test "a module found another way counts until its place is named", %{tmp_dir: root, app: app} do
    assert [%{message: message}] = check(root, app, [], "1\n")
    assert message =~ "2 modules"
    assert message =~ "Fr12281.Mail ("

    assert check(root, app, [discovery: ["**/lib/channels/**"]], "1\n") == []
  end

  @tag scenario: "verification/FR-12281/S3"
  test "a build with no module says so and fails nothing", %{tmp_dir: root, app: app} do
    assert [%{advisory: true, message: "read 0 compiled modules" <> _}] =
             check(root, %{app | beams: []}, [], "0\n")
  end
end
