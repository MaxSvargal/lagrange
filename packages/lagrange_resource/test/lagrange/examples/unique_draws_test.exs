defmodule Lagrange.Examples.UniqueDrawsTest do
  @moduledoc """
  `verification/FR-9112`: a unique identity value the kit draws comes from the test's seed, so
  one ExUnit seed draws the same values on every run.
  """
  # protects: verification/FR-9112
  use ExUnit.Case, async: true

  alias Lagrange.Examples.Given

  # ExUnit seeds each test process's `:rand` from the run's seed and the test's name; a process
  # seeded the same way stands for the same test of another run with that seed.
  defp draws(seed) do
    task =
      Task.async(fn ->
        :rand.seed(:exsss, seed)
        for name <- [:slug, :slug, :email], do: Given.unique(name)
      end)

    Task.await(task)
  end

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
end
