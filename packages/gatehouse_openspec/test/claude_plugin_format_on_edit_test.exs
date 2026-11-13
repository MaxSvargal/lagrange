defmodule Gatehouse.OpenSpec.ClaudePluginFormatOnEditTest do
  @moduledoc """
  The post-edit format hook formats an edited Elixir file of a gated
  checkout and never blocks the edit (`verification/FR-1161`), over a
  `mix` stub that logs each command with its directory and paths.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1161

  @script Path.expand("../priv/claude_plugin/scripts/format-on-edit.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/usr/bin/env bash
    printf '%s dir=%s deps=%s\\n' "$*" "$(pwd -P)" "${MIX_DEPS_PATH-unset}" >> "#{dir}/mix.log"
    [ -n "${MIX_STUB_FAIL:-}" ] && { echo "$MIX_STUB_FAIL"; exit 1; }
    exit 0
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    checkout = Path.join(dir, "lane")
    File.mkdir_p!(Path.join(checkout, "lib"))
    File.write!(Path.join(checkout, ".gatehouse.exs"), "[]\n")

    {:ok, bin: bin, checkout: checkout, log: Path.join(dir, "mix.log")}
  end

  defp touch(path) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "")
    path
  end

  defp edit(ctx, file, env \\ []) do
    input_file = Path.join(ctx.tmp_dir, "input.json")
    File.write!(input_file, JSON.encode!(%{tool_input: %{file_path: file}}))

    System.cmd("bash", ["-c", ~s("$0" < "$1"), @script, input_file],
      env:
        [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"MIX_DEPS_PATH", nil},
          {"MIX_BUILD_PATH", nil}
        ] ++ env,
      stderr_to_stdout: true
    )
  end

  defp log(ctx) do
    case File.read(ctx.log) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp real(path) do
    {out, 0} = System.cmd("bash", ["-c", ~s(cd "$0" && pwd -P), path])
    String.trim(out)
  end

  @tag scenario: "verification/FR-1161/S1"
  test "verification/FR-1161/S1 an Elixir file is formatted", ctx do
    file = touch(Path.join(ctx.checkout, "lib/a.ex"))

    assert {_, 0} = edit(ctx, file)
    assert log(ctx) == ["format #{file} dir=#{real(ctx.checkout)} deps=unset"]
  end

  @tag scenario: "verification/FR-1161/S2"
  test "verification/FR-1161/S2 another file type is skipped", ctx do
    file = touch(Path.join(ctx.checkout, "README.md"))

    assert {_, 0} = edit(ctx, file)
    assert log(ctx) == []
  end

  @tag scenario: "verification/FR-1161/S3"
  test "verification/FR-1161/S3 a file outside a gated root is skipped", ctx do
    {loose, 0} = System.cmd("mktemp", ["-d"])
    loose = String.trim(loose)
    on_exit(fn -> File.rm_rf!(loose) end)
    file = touch(Path.join(loose, "a.ex"))

    assert {_, 0} = edit(ctx, file)
    assert log(ctx) == []
  end

  @tag scenario: "verification/FR-1161/S4"
  test "verification/FR-1161/S4 the stamp's deps path is used", ctx do
    file = touch(Path.join(ctx.checkout, "lib/a.exs"))
    File.mkdir_p!(Path.join(ctx.checkout, "_build"))

    File.write!(
      Path.join(ctx.checkout, "_build/gatehouse_prepared"),
      "hash env\nMIX_DEPS_PATH=/shared/deps\n"
    )

    assert {_, 0} = edit(ctx, file, [{"MIX_DEPS_PATH", "/hook/deps"}])
    assert [line] = log(ctx)
    assert line =~ "deps=/shared/deps"
  end

  @tag scenario: "verification/FR-1161/S5"
  test "verification/FR-1161/S5 a format failure does not block", ctx do
    file = touch(Path.join(ctx.checkout, "lib/a.ex"))

    assert {output, 0} = edit(ctx, file, [{"MIX_STUB_FAIL", "syntax error in a.ex"}])
    assert output =~ "syntax error in a.ex"
  end
end
