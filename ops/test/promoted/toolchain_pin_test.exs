# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Axonn.Contract.ToolchainPinTest do
  @moduledoc """
  `deployment/FR-004/S1` -- the toolchain this tree is built under is stated
  once, in `mise.toml`, and every consumer reads it.

  Walks the TRACKED tree (`git ls-files`, so the ignored worktrees and
  transcripts are never read) for every shape a version declaration takes in
  this repository: a mise or asdf pin, a CI `*-version:` input, a shell
  `*_VERSION=` default, a `.nvmrc`. Exactly one file may declare each of
  erlang, elixir and node, and that file is `mise.toml`.

  ⚠️ **Docker base images are graded for AGREEMENT, not for absence.** A
  `FROM elixir:<tag>` names a published image, and the tag is the only way to
  say which one; the containers under `docker/` that build this tree can
  restate the pin but must restate it exactly. That is weaker than one
  statement and is recorded as such in `tasks.md` for the operator to ratify.
  `docker/Dockerfile.sandbox-fullstack` is outside this entirely: it is the
  toolchain TENANT applications are built with, which is a product decision
  (`prewarm_elixir_floor_test.exs` grades it) and not this tree's compiler.

  Written under the operator waiver of 2026-09-21 recorded in `tasks.md`.
  """
  use ExUnit.Case, async: true

  @moduletag scenario: "deployment/FR-004/S1"

  @tools ~w(erlang elixir node)
  @tenant_image "docker/Dockerfile.sandbox-fullstack"

  defp root, do: Path.expand("../../..", __DIR__)

  defp tracked do
    {out, 0} = System.cmd("git", ["ls-files", "-z"], cd: root())

    out
    |> String.split(<<0>>, trim: true)
    |> Enum.reject(&String.starts_with?(&1, ["openspec/", "deps/"]))
  end

  defp read(path), do: File.read!(Path.join(root(), path))

  # {tool, file} for every declaration in `path`.
  defp declarations(path) do
    base = Path.basename(path)

    cond do
      base in ["mise.toml", ".mise.toml"] ->
        for tool <- @tools, read(path) =~ ~r/^\s*#{tool}\s*=/m, do: tool

      base == ".tool-versions" ->
        for line <- String.split(read(path), "\n"),
            [_, tool] <- [Regex.run(~r/^(erlang|elixir|nodejs|node)\s+\S/, line)],
            do: normalise(tool)

      base in [".nvmrc", ".node-version"] ->
        ["node"]

      base in [".erlang-version", ".elixir-version"] ->
        [base |> String.trim_leading(".") |> String.trim_trailing("-version")]

      String.starts_with?(base, "Dockerfile") ->
        []

      binary_file?(path) ->
        []

      true ->
        content = read(path)

        for {var, tool} <- [
              {"ERLANG", "erlang"},
              {"OTP", "erlang"},
              {"ELIXIR", "elixir"},
              {"NODE", "node"}
            ],
            content =~ ~r/(^|\s)#{var}_VERSION=["']?\d/m or
              content =~ ~r/\$\{#{var}_VERSION:-["']?\d/,
            uniq: true,
            do: tool
    end
  end

  defp normalise("nodejs"), do: "node"
  defp normalise(tool), do: tool

  defp binary_file?(path) do
    Path.extname(path) in ~w(.png .jpg .jpeg .gif .webp .ico .woff .woff2 .ttf .otf .pdf .gz .zip .beam .pen)
  end

  defp mise_pins do
    content = read("mise.toml")

    for tool <- @tools, into: %{} do
      [_, version] = Regex.run(~r/^\s*#{tool}\s*=\s*"([^"]+)"/m, content)
      {tool, version}
    end
  end

  test "each of erlang, elixir and node is declared by exactly one file, mise.toml" do
    assert File.exists?(Path.join(root(), "mise.toml")), "there is no mise.toml at the repo root"

    by_tool =
      tracked()
      |> Enum.flat_map(fn path -> for tool <- declarations(path), do: {tool, path} end)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

    for tool <- @tools do
      files = by_tool |> Map.get(tool, []) |> Enum.uniq() |> Enum.sort()

      assert files == ["mise.toml"],
             "#{tool} is declared by #{inspect(files)}; exactly one statement, mise.toml, is allowed"
    end
  end

  @tag subject: "deployment/FR-004/ci-installs-its-toolchain-from"
  test "CI installs its toolchain from mise.toml rather than from a literal" do
    assert read(".gitlab-ci.yml") =~ ~r/^\s+- mise install$/m
  end

  @tag subject: "deployment/FR-004/every-docker-image-that-builds"
  test "every Docker image that builds this tree restates the pin exactly" do
    pins = mise_pins()
    otp_major = pins["erlang"] |> String.split(".") |> hd()

    dockerfiles =
      tracked()
      |> Enum.filter(&String.starts_with?(Path.basename(&1), "Dockerfile"))
      |> Enum.reject(&(&1 == @tenant_image))

    for path <- dockerfiles, content = read(path) do
      for [_, tag] <-
            Regex.scan(~r/^FROM\s+(?:hexpm\/)?elixir:(\S+?)(?:-slim)?(?:\s|$)/m, content) do
        assert tag == pins["elixir"] or tag == "#{pins["elixir"]}-otp-#{otp_major}",
               "#{path} builds FROM elixir:#{tag}; mise.toml pins elixir #{pins["elixir"]}"
      end

      for [_, tag] <- Regex.scan(~r/^FROM\s+erlang:(\S+)/m, content) do
        assert tag in [pins["erlang"], otp_major],
               "#{path} builds FROM erlang:#{tag}; mise.toml pins erlang #{pins["erlang"]}"
      end

      for [_, version] <- Regex.scan(~r/^ARG\s+NODE_VERSION=(\S+)/m, content) do
        assert version == pins["node"],
               "#{path} defaults NODE_VERSION=#{version}; mise.toml pins node #{pins["node"]}"
      end
    end
  end
end
