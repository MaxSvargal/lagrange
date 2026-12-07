defmodule Lagrange.Examples.UniqueDrawsTest do
  @moduledoc """
  `verification/FR-9112`: a unique identity value the kit draws comes from the test's seed, so
  one ExUnit seed draws the same values on every run; a value drawn for a string attribute covers
  its constraints' domain, not one fixed shape.
  """
  # protects: verification/FR-9112
  use ExUnit.Case, async: true

  alias Lagrange.Examples.Given

  # ExUnit seeds each test process's `:rand` from the run's seed and the test's name; a process
  # seeded the same way stands for the same test of another run with that seed.
  defp draws(seed, draw \\ fn -> for name <- [:slug, :slug, :email], do: Given.unique(name) end) do
    task =
      Task.async(fn ->
        :rand.seed(:exsss, seed)
        draw.()
      end)

    Task.await(task)
  end

  defp drawn(attribute),
    do: for(n <- 1..60, do: draws({n, n, n}, fn -> Given.unique(:provider, attribute) end))

  @tag subject: "verification/FR-9112/one-seed-draws-the-same-unique-values"
  test "one seed draws the same unique values on every run, distinct within the run" do
    first = draws({1, 2, 3})

    assert first == draws({1, 2, 3})
    assert first != draws({4, 5, 6})
    assert length(Enum.uniq(first)) == 3
    assert [<<"slug-", _::binary>>, <<"slug-", _::binary>>, <<"email-", _::binary>>] = first
  end

  @tag subject: "verification/FR-9112/a-test-process-draws-from-the-exunit-seed"
  test "a test process draws from the seed ExUnit gave it" do
    assert :rand.export_seed() != :undefined
    assert Given.unique(:slug) != Given.unique(:slug)
  end

  @tag subject: "verification/FR-9112/a-string-identity-draws-its-whole-domain"
  test "a string identity value varies its length and alphabet with the seed, within its constraints" do
    free = %{type: Ash.Type.String, constraints: [trim?: false]}
    values = drawn(free)

    assert values == drawn(free)
    assert length(Enum.uniq(values)) == length(values)
    assert values |> Enum.map(&rem(byte_size(&1), 2)) |> Enum.uniq() |> Enum.sort() == [0, 1]
    assert values |> Enum.map(&String.length/1) |> Enum.uniq() |> length() > 5
    assert Enum.any?(values, &(not String.match?(&1, ~r/^[\x20-\x7e]*$/u)))
    assert Enum.any?(values, &String.match?(&1, ~r/^[A-Za-z0-9]+$/))
    refute Enum.any?(values, &String.starts_with?(&1, "provider-"))

    short = %{type: Ash.Type.String, constraints: [max_length: 12, trim?: true]}

    for value <- drawn(short) do
      assert String.length(value) <= 12
      assert {:ok, ^value} = Ash.Type.apply_constraints(Ash.Type.String, value, short.constraints)
    end

    slug = %{type: Ash.Type.String, constraints: [match: ~r/^[a-z0-9-]+$/]}
    assert Enum.all?(drawn(slug), &String.match?(&1, ~r/^provider-\d+$/))
  end
end
