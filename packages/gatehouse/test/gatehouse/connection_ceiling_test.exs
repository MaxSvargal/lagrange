defmodule Gatehouse.ConnectionCeilingTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Connection

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @framework %{
    "api.snapshot" => "module Fw.Open\n",
    "lib/fw/open.ex" => "defmodule Fw.Open do\n  @moduledoc \"Open.\"\nend\n",
    "lib/fw/hidden.ex" => "defmodule Fw.Hidden do\n  @moduledoc false\nend\n"
  }

  defp put(dir, files) do
    for {rel, body} <- files do
      path = Path.join(dir, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    dir
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp product(dir, files) do
    framework = put(Path.join(dir, "elsewhere/packages/lagrange_fw"), @framework)
    root = put(Path.join(dir, "product"), files)
    git(root, ~w(init -b main -q))
    git(root, ~w(add -A))
    git(root, ~w(-c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm base))
    {root, [framework]}
  end

  @tag scenario: "platform/FR-089/S1"
  test "a new framework key past the ceiling fails naming the key", %{tmp_dir: dir} do
    {root, fw} =
      product(dir, %{
        "connection.ceiling" => "# header\n1\n",
        "config/config.exs" => "import Config\nconfig :lagrange_fw, kept: true\n"
      })

    put(root, %{
      "config/config.exs" => "import Config\nconfig :lagrange_fw, kept: true\n",
      "config/test.exs" => "import Config\nconfig :lagrange_fw, Fw.Hidden, added: true\n"
    })

    assert {:error, report} = Connection.verdict(root, "connection.ceiling", fw)
    assert report =~ "2 framework keys set, over the 1 that connection.ceiling allows"
    assert report =~ ":lagrange_fw, Fw.Hidden  config/test.exs"
    refute report =~ "kept"
  end

  @tag scenario: "platform/FR-089/S2"
  test "a falling count passes and prints the lower ceiling", %{tmp_dir: dir} do
    {root, fw} =
      product(dir, %{
        "connection.ceiling" => "2\n",
        "config/config.exs" =>
          "import Config\nconfig :lagrange_fw, a: 1\nconfig :lagrange_fw, b: 2\n"
      })

    put(root, %{"config/config.exs" => "import Config\nconfig :lagrange_fw, a: 1\n"})

    assert {:ok, report} = Connection.verdict(root, "connection.ceiling", fw)
    assert report =~ "under the 2: lower connection.ceiling to 1"
  end

  @tag subject: "Gatehouse.Connection.verdict/3/missing-ceiling"
  test "a missing ceiling file fails naming the path and today's count", %{tmp_dir: dir} do
    {root, fw} = product(dir, %{"config/config.exs" => "config :lagrange_fw, a: 1\n"})

    assert {:error, report} = Connection.verdict(root, "connection.ceiling", fw)
    assert report =~ "no ceiling at connection.ceiling"
    assert report =~ "commit 1 there"
  end

  @tag subject: "Gatehouse.Connection.verdict/3/swap-at-equal-count"
  test "a swap at equal count passes and names the new key", %{tmp_dir: dir} do
    {root, fw} =
      product(dir, %{
        "connection.ceiling" => "1\n",
        "config/config.exs" => "config :lagrange_fw, a: 1\n"
      })

    put(root, %{"config/config.exs" => "config :lagrange_fw, b: 1\n"})

    assert {:ok, report} = Connection.verdict(root, "connection.ceiling", fw)
    assert report =~ "at the ceiling"
    assert report =~ "newly set:\n  :lagrange_fw, :b  config/config.exs"
  end

  @tag subject: "Gatehouse.Connection.verdict/3/what-counts"
  test "what counts is read off the AST, by root key and by framework module", %{tmp_dir: dir} do
    {root, fw} =
      product(dir, %{
        "connection.ceiling" => "0\n",
        "config/config.exs" => """
        import Config
        alias Fw.Hidden, as: H

        # config :lagrange_fw, in_a_comment: true
        config :lagrange_fw, one: 1, two: 2
        config :lagrange_fw, Fw.Open, three: 3, four: 4
        config :lagrange_fw, :five, 5
        config :product, H, six: 6
        config :product, Product.Repo, url: "x"
        config :product, Fw.NotDefined, url: "x"
        config :logger, level: :warning

        for {app, opts} <- Fw.Open.config() do
          config app, opts
        end

        if config_env() == :prod do
          config :lagrange_fw, seven: 7
        end
        """,
        "apps/web/config/config.exs" => "import Config\nconfig :lagrange_fw, eight: 8\n"
      })

    assert {:error, report} = Connection.verdict(root, "connection.ceiling", fw)
    assert report =~ "7 framework keys set"

    for key <- [
          ":lagrange_fw, :one  config/config.exs",
          ":lagrange_fw, :two  config/config.exs",
          ":lagrange_fw, Fw.Open  config/config.exs",
          ":lagrange_fw, :five  config/config.exs",
          ":product, Fw.Hidden  config/config.exs",
          ":lagrange_fw, :seven  config/config.exs",
          ":lagrange_fw, :eight  apps/web/config/config.exs"
        ],
        do: assert(report =~ key)
  end

  @tag subject: "Gatehouse.Connection.verdict/3/config-is-not-evaluated"
  test "a config file is read without evaluating it", %{tmp_dir: dir} do
    witness = Path.join(dir, "evaluated")

    {root, fw} =
      product(dir, %{
        "connection.ceiling" => "1\n",
        "config/config.exs" => """
        File.write!(#{inspect(witness)}, "")
        config :lagrange_fw, a: 1
        """
      })

    assert {:ok, _report} = Connection.verdict(root, "connection.ceiling", fw)
    refute File.exists?(witness)
  end

  @tag subject: "Gatehouse.Steps.step/1/connection"
  test "a keyword gate names the step on the product's ceiling file" do
    assert %{name: "connection", command: "gatehouse.connection --ceiling connection.ceiling"} =
             Gatehouse.Steps.step(:connection)
  end
end
