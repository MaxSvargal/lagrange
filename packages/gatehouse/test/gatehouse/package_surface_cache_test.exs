defmodule Gatehouse.PackageSurfaceCacheTest do
  @moduledoc "`testing/FR-1052`: `package_surface` parses only the files whose content changed."
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @api "packages/a/lib/alpha/api.ex"
  @user "packages/b/lib/beta/user.ex"

  # The source cache outlives a test run, so each write is new content.
  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body <> "# #{System.os_time()}\n")
  end

  defp fixture(tmp) do
    write(
      tmp,
      ".gatehouse.exs",
      ~s([package_surface: [packages: "packages/*", consumers: ["packages/*"]]]\n)
    )

    write(tmp, "packages/a/mix.exs", "defmodule Alpha.MixProject do\nend\n")
    write(tmp, "packages/b/mix.exs", "defmodule Beta.MixProject do\nend\n")

    write(tmp, @api, """
    defmodule Alpha.Api do
      @moduledoc "The entry point."
      @moduledoc tier: :public
      def hi, do: :hi
    end
    """)

    write(tmp, @user, "defmodule Beta.User do\n  def go, do: Alpha.Api.hi()\nend\n")
  end

  # A trace session of its own (OTP 27) holds its own flags and call pattern, so a
  # neighbour tracing the same function runs beside it. A process cannot be its own
  # tracer, so a collector keeps the sources parsed.
  defp parsed(tmp, fun) do
    test = self()

    collector =
      spawn_link(fn ->
        receive do
          :sources -> send(test, {:sources, sources([])})
        end
      end)

    session = :trace.session_create(__MODULE__, collector, [])
    :trace.process(session, test, true, [:call, :set_on_spawn])
    :trace.function(session, {Code, :string_to_quoted, :_}, true, [:local])

    result =
      try do
        fun.()
      after
        :trace.session_destroy(session)
      end

    ref = :erlang.trace_delivered(:all)
    assert_receive {:trace_delivered, :all, ^ref}
    send(collector, :sources)
    assert_receive {:sources, sources}

    files =
      for rel <- [@api, @user, "packages/a/mix.exs", "packages/b/mix.exs"],
          File.read!(Path.join(tmp, rel)) in sources,
          do: rel

    {files, {result, shell()}}
  end

  defp sources(acc) do
    receive do
      {:trace, _, :call, {Code, :string_to_quoted, [source | _]}} -> sources([source | acc])
    after
      0 -> acc
    end
  end

  defp shell(acc \\ []) do
    receive do
      {:mix_shell, kind, message} -> shell([{kind, message} | acc])
    after
      0 -> Enum.sort(acc)
    end
  end

  defp run(tmp), do: parsed(tmp, fn -> PackageSurface.main([], tmp) end)

  @tag subject: "testing/FR-1052/S1"
  test "a second run with nothing changed parses no file and reports the same", %{tmp_dir: tmp} do
    fixture(tmp)
    {first, findings} = run(tmp)
    assert @user in first

    assert {[], ^findings} = run(tmp)
  end

  test "a second tree reuses identical sources and keeps its own consumers", %{tmp_dir: tmp} do
    fixture(tmp)
    {first, findings} = run(tmp)
    assert @api in first
    other = Path.join(tmp, "copy")
    File.mkdir_p!(other)
    File.cp!(Path.join(tmp, ".gatehouse.exs"), Path.join(other, ".gatehouse.exs"))
    File.cp_r!(Path.join(tmp, "packages"), Path.join(other, "packages"))
    assert {[], copied} = run(other)

    assert String.replace(inspect(copied), Path.relative_to_cwd(other), Path.relative_to_cwd(tmp)) ==
             inspect(findings)

    write(other, @user, "defmodule Beta.User do\n  def go, do: :bye\nend\n")
    assert {[@user], {_, report}} = run(other)
    assert inspect(report) =~ "unused: Alpha.Api hi/0"
    assert {[], ^findings} = run(tmp)
  end

  @tag subject: "testing/FR-1052/S2"
  test "an edited consumer is the only file read again, and the export it dropped is reported",
       %{tmp_dir: tmp} do
    fixture(tmp)
    {_, {_, before}} = run(tmp)
    refute inspect(before) =~ "unused: Alpha.Api hi/0"

    write(tmp, @user, "defmodule Beta.User do\n  def go, do: :bye\nend\n")
    {files, {_, report}} = run(tmp)

    assert files == [@user]
    assert inspect(report) =~ "unused: Alpha.Api hi/0"
  end
end
