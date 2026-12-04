defmodule Gatehouse.LagrangeCiTest do
  # protects: testing/FR-1457, `lagrange-ci` refuses a bad call before any host is asked, runs
  # `mix gatehouse.remote GATE [REF] --wait` in the checkout for a good one, and
  # `mix gatehouse.ci.install` links it without replacing a foreign file
  # guards: priv/bin/lagrange-ci, Mix.Tasks.Gatehouse.Ci.Install
  use ExUnit.Case, async: true

  alias Mix.Tasks.Gatehouse.Ci.Install

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.expand("../../priv/bin/lagrange-ci", __DIR__)

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    checkout = Path.join(dir, "checkout")
    calls = Path.join(dir, "calls")
    File.mkdir_p!(bin)
    File.mkdir_p!(checkout)
    File.write!(Path.join(checkout, "mix.exs"), "")
    File.write!(Path.join(checkout, ".gatehouse.exs"), "[]\n")

    # Both record any call: `ssh` must never be reached by a bad call, and
    # `mix` shows what a good call runs and where.
    for tool <- ["ssh", "mix"] do
      File.write!(Path.join(bin, tool), """
      #!/bin/sh
      printf '%s %s %s\\n' '#{tool}' "$PWD" "$*" >> '#{calls}'
      """)

      File.chmod!(Path.join(bin, tool), 0o755)
    end

    %{bin: bin, checkout: checkout, calls: calls}
  end

  defp ci(args, bin) do
    System.cmd(@script, args,
      env: [{"PATH", bin <> ":" <> System.get_env("PATH")}],
      stderr_to_stdout: true
    )
  end

  defp calls(file) do
    case File.read(file) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      _ -> []
    end
  end

  describe "testing/FR-1457/S2" do
    @describetag scenario: "testing/FR-1457/S2"

    test "a bad call exits 2 and contacts no host", %{tmp_dir: dir, bin: bin, checkout: checkout} do
      for args <- [
            [checkout, "deploy"],
            [checkout, "precommit", "--upload-pack=x"],
            [dir, "precommit"],
            [checkout, "step:a;b"],
            [checkout],
            [checkout, "precommit", "HEAD", "extra"]
          ] do
        {out, status} = ci(args, bin)
        assert status == 2, "#{inspect(args)}: #{out}"
        assert out =~ "usage: lagrange-ci", out
      end

      assert calls(Path.join(dir, "calls")) == []
    end

    test "a good call runs the remote task with --wait in the checkout", %{
      bin: bin,
      checkout: checkout,
      calls: calls
    } do
      {_, 0} = ci([checkout, "step:compile.warnings", "HEAD~1"], bin)
      {_, 0} = ci([checkout, "prepush"], bin)

      real =
        Path.expand(checkout)
        |> then(&elem(System.cmd("pwd", ["-P"], cd: &1), 0))
        |> String.trim()

      assert calls(calls) == [
               "mix #{real} gatehouse.remote step:compile.warnings HEAD~1 --wait",
               "mix #{real} gatehouse.remote prepush --wait"
             ]
    end
  end

  describe "testing/FR-1457/S3" do
    @describetag scenario: "testing/FR-1457/S3"

    test "the install links the script, again over its own link", %{tmp_dir: dir} do
      bin = Path.join(dir, "home-bin")

      Install.run(["--bin", bin])
      Install.run(["--bin", bin])

      link = Path.join(bin, "lagrange-ci")
      assert {:ok, target} = File.read_link(link)
      assert File.read!(target) == File.read!(@script)
      assert Path.basename(target) == "lagrange-ci"
    end

    test "the install keeps a plain file and refuses, naming it", %{tmp_dir: dir} do
      bin = Path.join(dir, "home-bin")
      File.mkdir_p!(bin)
      File.write!(Path.join(bin, "lagrange-ci"), "mine\n")

      error = assert_raise Mix.Error, fn -> Install.run(["--bin", bin]) end

      assert error.message =~ Path.join(bin, "lagrange-ci")
      assert File.read!(Path.join(bin, "lagrange-ci")) == "mine\n"
    end
  end
end
