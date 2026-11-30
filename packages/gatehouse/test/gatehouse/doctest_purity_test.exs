defmodule Gatehouse.DoctestPurityTest do
  @moduledoc """
  `verification/FR-1251`: a doctest of a function that reaches a repo, an
  Ash action, a process message, the clock or the file system is refused,
  and a module with `iex>` examples that no doctest runs fails.
  """
  # protects: verification/FR-1251
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Gatehouse.Doctests

  @fixtures """
  defmodule Gatehouse.DoctestPurityTest.Repo do
    def insert!(row), do: row
  end

  defmodule Gatehouse.DoctestPurityTest.Impure do
    @doc \"\"\"
        iex> Gatehouse.DoctestPurityTest.Impure.save(1)
        1
    \"\"\"
    def save(row), do: checked(row)

    @doc \"\"\"
        iex> Gatehouse.DoctestPurityTest.Impure.twice(1)
        2
    \"\"\"
    def twice(n), do: n * 2

    defp checked(row), do: stored(row)
    defp stored(row), do: Gatehouse.DoctestPurityTest.Repo.insert!(row)
  end

  defmodule Gatehouse.DoctestPurityTest.Clocked do
    @doc \"\"\"
        iex> Gatehouse.DoctestPurityTest.Clocked.stamp()
        1
    \"\"\"
    def stamp, do: {DateTime.utc_now(), File.cwd!()}

    @doc \"\"\"
        iex> Gatehouse.DoctestPurityTest.Clocked.ping(self())
        :ok
    \"\"\"
    def ping(pid) do
      send(pid, :ping)

      receive do
        :pong -> Ash.read!(:x)
      after
        0 -> :ok
      end
    end
  end

  defmodule Gatehouse.DoctestPurityTest.Pure do
    @doc \"\"\"
        iex> Gatehouse.DoctestPurityTest.Pure.half(4)
        2
    \"\"\"
    def half(n), do: div(n, 2)

    def unexampled, do: File.read("x")
  end
  """

  setup_all do
    dir = Path.join(System.tmp_dir!(), "doctests-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)

    beams =
      for {module, beam} <- compiled(), into: %{} do
        path = Path.join(dir, "#{module}.beam")
        File.write!(path, beam)
        {module |> inspect() |> String.split(".") |> List.last(), path}
      end

    {:ok, beams: beams}
  end

  # A test run compiles no docs; the fixtures need theirs.
  defp compiled do
    kept = for option <- [:docs, :debug_info], do: {option, Code.get_compiler_option(option)}
    for {option, _value} <- kept, do: Code.put_compiler_option(option, true)

    try do
      Code.compile_string(@fixtures)
    after
      for {option, value} <- kept, do: Code.put_compiler_option(option, value)
    end
  end

  defp unit(beams, names, test, listed \\ []) do
    %{
      package: "kit",
      beams: Enum.map(names, &Map.fetch!(beams, &1)),
      tests: [{"test/kit_test.exs", test}],
      listed: listed
    }
  end

  defp messages(unit), do: unit |> Doctests.check() |> Enum.map(& &1.message)

  @tag scenario: "verification/FR-1251/S1"
  @tag subject: "verification/FR-1251/S1/a-doctest-of-an-impure-function"
  test "a doctest of a function that reaches the repo through private calls is refused", %{
    beams: beams
  } do
    assert [message] =
             messages(unit(beams, ["Impure"], "doctest Gatehouse.DoctestPurityTest.Impure"))

    assert message =~ "Gatehouse.DoctestPurityTest.Impure"
    assert message =~ "save/1"
    assert message =~ "Repo.insert!"
  end

  @tag subject: "verification/FR-1251/S1/only-and-except"
  test "a doctest that runs only the pure function is accepted", %{beams: beams} do
    name = "Gatehouse.DoctestPurityTest.Impure"
    assert messages(unit(beams, ["Impure"], "doctest #{name}, only: [twice: 1]")) == []
    assert messages(unit(beams, ["Impure"], "doctest #{name}, except: [save: 1]")) == []

    aliased = "alias Gatehouse.DoctestPurityTest.{Impure, Pure}\ndoctest Impure, only: [save: 1]"
    assert [_impure] = messages(unit(beams, ["Impure"], aliased))
  end

  @tag subject: "verification/FR-1251/S1/clock-files-and-processes"
  test "the clock, the file system, a message and an Ash action are each named", %{beams: beams} do
    text =
      unit(beams, ["Clocked"], "doctest Gatehouse.DoctestPurityTest.Clocked")
      |> messages()
      |> Enum.join("\n")

    for call <- ["DateTime.utc_now", "File.cwd!", ":erlang.send", "receive", "Ash.read!"],
        do: assert(text =~ call)
  end

  @tag scenario: "verification/FR-1251/S2"
  @tag subject: "verification/FR-1251/S2/a-doctest-nobody-runs"
  test "a pure module with examples and no doctest of it fails, unless listed with a reason", %{
    beams: beams
  } do
    assert [message] = messages(unit(beams, ["Pure"], "test \"x\", do: :ok"))
    assert message =~ "Gatehouse.DoctestPurityTest.Pure"
    assert message =~ "no doctest"

    assert messages(unit(beams, ["Pure"], "doctest Gatehouse.DoctestPurityTest.Pure")) == []

    listed = [{Gatehouse.DoctestPurityTest.Pure, "shows a running system"}]
    assert messages(unit(beams, ["Pure"], "", listed)) == []
    assert [_] = messages(unit(beams, ["Pure"], "", [{Gatehouse.DoctestPurityTest.Pure, " "}]))
  end
end
