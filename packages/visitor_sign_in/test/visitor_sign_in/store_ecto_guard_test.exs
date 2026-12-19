# protects: accounts/FR-103 the Ecto store compiles without a warning where Ecto.Migration is loaded but its runner is not
defmodule VisitorSignIn.StoreEctoGuardTest do
  @moduledoc """
  631 loop sessions in the week to 2026-12-19 opened their compile output
  with "Ecto.Migration.Runner.end_command/0 is undefined": an umbrella compile
  had loaded `Ecto.Migration` while `ecto_sql`, a test-only dependency here,
  was off this package's code path.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: true

  @tag scenario: "accounts/FR-103/S1"
  test "with Ecto.Migration loaded and no runner the migration module is left out, unwarned",
       %{tmp_dir: dir} do
    ebin = Path.dirname(:code.which(Ecto.Migration))

    for beam <- Path.wildcard(Path.join(ebin, "Elixir.Ecto.Migration*.beam")),
        Path.basename(beam) != "Elixir.Ecto.Migration.Runner.beam",
        do: File.cp!(beam, Path.join(dir, Path.basename(beam)))

    source = Path.expand("../../lib/visitor_sign_in/store/ecto.ex", __DIR__)

    script =
      "Code.ensure_loaded!(Ecto.Migration); Code.compile_file(#{inspect(source)}); " <>
        "IO.puts(Code.ensure_loaded?(VisitorSignIn.Store.Ecto.Migration))"

    paths =
      for mod <- [Ecto, Plug, Jason], dir <- [Path.dirname(:code.which(mod))], do: ["-pa", dir]

    {out, 0} =
      System.cmd("elixir", List.flatten(paths) ++ ["-pa", dir, "-e", script],
        stderr_to_stdout: true
      )

    refute out =~ "is undefined", out
    assert String.trim(out) |> String.split("\n") |> List.last() == "false", out
  end
end
