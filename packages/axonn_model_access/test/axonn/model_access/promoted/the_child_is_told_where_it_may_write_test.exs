# on 2026-09-21, when the change was archived.

defmodule Promoted.TheChildIsToldWhereItMayWriteTest do
  @moduledoc """
  `{#model-access/FR-022/S5}` -- the child is told where it may write.

  The owner's second report is a child that wrote to a literal `/tmp` path. No
  setting moves a literal, and the boundary is correct to refuse it -- so the
  only thing that removes the case is telling the child, in the invocation the
  platform composes, which directory is its own.

  ⚠️ **Asserted against the pinned `TMPDIR`, never against a literal.** A
  statement naming `/tmp` would read correctly and be false, and a statement
  naming a path that drifted from `pinned_env/1`'s would be worse than silence:
  the child would relocate its writes to a second denied path.

  Since `agents/FR-279` the statement names the directory by its variable,
  `$TMPDIR`, rather than by its path, so every run's system prompt is the
  same. The two are still asserted against each other: the statement names
  `$TMPDIR`, and the child's pinned environment sets it to its own scratch.
  """

  use ExUnit.Case, async: true

  alias Axonn.ModelAccess.Cli.Args
  alias Axonn.ModelAccess.Cli.Env

  @flag "--append-system-prompt"

  setup do
    home = Path.join(System.tmp_dir!(), "fr022-s5-#{System.unique_integer([:positive])}")
    File.mkdir_p!(home)
    on_exit(fn -> File.rm_rf!(home) end)

    tmpdir =
      [home: home]
      |> Env.pinned_env()
      |> List.keyfind("TMPDIR", 0)
      |> elem(1)

    %{home: home, tmpdir: tmpdir}
  end

  defp statement(args) do
    case Enum.find_index(args, &(&1 == @flag)) do
      nil -> nil
      index -> Enum.at(args, index + 1)
    end
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/pinned-invocation-carries-statement-naming"
  test "the pinned invocation carries a statement naming the directory the child may write to",
       %{home: home, tmpdir: tmpdir} do
    statement = statement(Args.pinned_config_args(home: home))

    assert is_binary(statement), "#{@flag} is not pinned on the invocation"
    assert statement =~ "`$TMPDIR`"
    assert String.starts_with?(tmpdir, home)
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/it-says-that-paths-outside"
  test "it says that paths outside the boundary are refused", %{home: home} do
    statement = statement(Args.pinned_config_args(home: home))

    assert is_binary(statement)
    assert statement =~ "refus"
  end

  @tag subject: "Axonn.ModelAccess.Cli.Args/statement-reaches-composed-invocation-not"
  test "the statement reaches the composed invocation, not only the pins", %{
    home: home,
    tmpdir: tmpdir
  } do
    statement = statement(Args.invocation_args("hello", home: home))

    assert is_binary(statement)
    assert statement =~ "`$TMPDIR`"
    assert String.starts_with?(tmpdir, home)
  end
end
