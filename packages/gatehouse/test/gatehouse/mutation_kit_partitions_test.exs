defmodule Gatehouse.Mutation.KitFocusTest do
  @moduledoc """
  `verification/FR-1241/S1` -- a weakened kit body survives: a package's
  `test_kit/` sources are in the default mutation scope, and a kit mutant
  runs against the kit's own suite.
  """
  # protects: verification/FR-1241 a diff to a kit's law body is mutated by default,
  # its survivor is listed, and the tests that kill its other mutants are the kit's own.
  use ExUnit.Case, async: true

  alias Gatehouse.MutationFixture, as: Fixture

  @moduletag timeout: 300_000
  @moduletag slow: "one run of the fixture package's suite per mutant of its law body"

  @law "test_kit/demo/law.ex"
  @law_test "test/demo/law_test.exs"

  setup_all do
    root = Fixture.write!("kit-focus")
    on_exit(fn -> File.rm_rf!(root) end)

    write!(root, ".gatehouse.exs", """
    [tests: [sources: ["lib/**/*.ex", "test_kit/**/*.ex"], tests: ["test/**/*_test.exs"], globals: ["mix.lock"]]]
    """)

    write!(root, "mix.exs", """
    defmodule Demo.MixProject do
      use Mix.Project

      def project, do: [app: :demo, version: "0.1.0", elixirc_paths: ["lib", "test_kit"], deps: []]
    end
    """)

    write!(root, @law, """
    defmodule Demo.Law do
      def assert_positive!(n) do
        unless is_integer(n), do: raise(ArgumentError, "not an integer")
        if n > 0, do: :ok, else: raise(ArgumentError, "not positive")
      end
    end
    """)

    write!(root, @law_test, """
    defmodule Demo.LawTest do
      use ExUnit.Case, async: true

      test "five is positive" do
        assert Demo.Law.assert_positive!(5) == :ok
      end
    end
    """)

    Fixture.git!(root, ["add", "-A"])

    Fixture.git!(root, [
      "-c",
      "user.name=fixture",
      "-c",
      "user.email=fixture@example.com",
      "commit",
      "-q",
      "-m",
      "a package with a kit"
    ])

    Fixture.edit!(
      root,
      @law,
      "    unless is_integer(n), do: raise(ArgumentError, \"not an integer\")\n",
      ""
    )

    %{
      root: root,
      mutants: Gatehouse.Mutation.run(root, Fixture.opts(base: "HEAD", timeout: 10_000))
    }
  end

  defp write!(root, path, body) do
    full = Path.join(root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, body)
  end

  @tag scenario: "verification/FR-1241/S1"
  @tag subject: "verification/FR-1241/S1"
  test "a diff to a kit's law body is mutated with no setting, and its survivor is listed",
       ctx do
    assert Gatehouse.Mutation.settings(ctx.root)[:sources] |> Enum.member?("test_kit/**/*.ex")

    law = Enum.filter(ctx.mutants, &(&1.file == @law))
    assert law != [], "no mutant of #{@law}: #{Enum.map_join(ctx.mutants, "\n", & &1.file)}"
    assert Enum.all?(law, &(&1.module == Demo.Law and &1.function == {:assert_positive!, 1}))

    line = Fixture.line_of(ctx.root, @law, "n > 0")

    assert Enum.any?(
             Gatehouse.Mutation.survivors(ctx.mutants),
             &(&1.file == @law and &1.line == line)
           )

    killed = Enum.filter(law, &(&1.outcome == :killed))
    assert killed != []
    assert Enum.all?(killed, &(&1.caught_by.file == @law_test))
  end

  @tag scenario: "verification/FR-1241/S1"
  @tag subject: "verification/FR-1241/S1/a-lib-only-setting-leaves-the-kit-out"
  test "a project that names `lib/` only as its sources plans no kit mutant", ctx do
    assert Gatehouse.Mutation.plan(ctx.root, base: "HEAD", sources: ["lib/**/*.ex"]) == []
  end
end
