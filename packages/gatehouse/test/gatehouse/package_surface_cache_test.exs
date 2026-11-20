defmodule Gatehouse.PackageSurfaceCacheTest do
  @moduledoc "`testing/FR-1052`: `package_surface` parses only the files whose content changed."
  # Sync: node_global -- the call trace pattern on Code.string_to_quoted/2 is node-global.
  use ExUnit.Case, async: false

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

  # A process cannot be its own tracer, so a collector keeps the sources parsed.
  defp parsed(tmp, fun) do
    test = self()

    collector =
      spawn_link(fn ->
        receive do
          :sources -> send(test, {:sources, sources([])})
        end
      end)

    :erlang.trace(test, true, [:call, :set_on_spawn, {:tracer, collector}])
    :erlang.trace_pattern({Code, :string_to_quoted, :_}, true, [:local])

    result =
      try do
        fun.()
      after
        :erlang.trace(test, false, [:call, :set_on_spawn])
        :erlang.trace_pattern({Code, :string_to_quoted, :_}, false, [:local])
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
