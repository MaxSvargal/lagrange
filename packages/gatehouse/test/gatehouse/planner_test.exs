defmodule Gatehouse.PlannerTest do
  use ExUnit.Case, async: true

  defmodule OnlyLib do
    @behaviour Gatehouse.Planner
    def plan(_scope, changed) do
      case Enum.filter(changed, &String.starts_with?(&1, "lib/")) do
        [] -> :skip
        paths -> {:run, paths}
      end
    end
  end

  test "the configured planner decides; the default runs every step whole" do
    assert Gatehouse.Planner.function([]).("format", []) == {:run, []}
    planner = Gatehouse.Planner.function(planner: OnlyLib)
    assert planner.("format", ["README.md"]) == :skip
    assert planner.("format", ["lib/a.ex"]) == {:run, ["lib/a.ex"]}
  end

  test "a scoped plan runs whole, on its selection, or skips" do
    assert Gatehouse.Planner.narrow(true, ["a"]) == {:run, []}
    assert Gatehouse.Planner.narrow(false, ["a"]) == {:run, ["a"]}
    assert Gatehouse.Planner.narrow(false, []) == :skip

    assert Gatehouse.Planner.captures(
             ["packages/b/lib/x.ex", "packages/a/mix.exs", "packages/b/mix.exs", "README.md"],
             ~r{\A(packages/[^/]+)/}
           ) == ["packages/a", "packages/b"]

    read = fn path -> if path == "gone.sh", do: {:error, :enoent}, else: {:ok, ""} end
    assert Gatehouse.Planner.existing(["a.sh", "gone.sh"], read) == ["a.sh"]
  end

  @segments ~w(lib test a b)
  @names ~w(a.ex b.exs x.sh c.md)

  defp path,
    do:
      Enum.join(
        Enum.map(1..:rand.uniform(3), fn _ -> Enum.random(@segments) end) ++ [Enum.random(@names)],
        "/"
      )

  defp glob do
    case :rand.uniform(3) do
      1 -> {:literal, path()}
      2 -> {:below, Enum.join(Enum.take_random(@segments, :rand.uniform(2)), "/")}
      3 -> {:ext, Enum.random(~w(ex exs sh md))}
    end
  end

  defp source({:literal, path}), do: path
  defp source({:below, dir}), do: dir <> "/**"
  defp source({:ext, ext}), do: "**/*." <> ext

  defp matches?({:literal, literal}, path), do: path == literal
  defp matches?({:below, dir}, path), do: String.starts_with?(path, dir <> "/")
  defp matches?({:ext, ext}, path), do: String.ends_with?(path, "." <> ext)

  test "a step with paths: runs iff some changed path matches one of its globs" do
    :rand.seed(:exsss, {1, 2, 3})

    for _ <- 1..500 do
      globs = Enum.map(1..:rand.uniform(3), fn _ -> glob() end)
      changed = Enum.map(1..(:rand.uniform(4) - 1)//1, fn _ -> path() end)

      step = %Gatehouse.Step{
        name: "s",
        run: fn _ -> :ok end,
        fix: nil,
        paths: Enum.map(globs, &source/1)
      }

      expected =
        if Enum.any?(changed, fn p -> Enum.any?(globs, &matches?(&1, p)) end),
          do: {:run, []},
          else: :skip

      assert Gatehouse.Planner.plan(step, changed, nil) == expected,
             "#{inspect(step.paths)} on #{inspect(changed)}"
    end
  end

  @tag scenario: "verification/FR-083/S1"
  test "a diff outside every declared glob skips the step" do
    step = %Gatehouse.Step{name: "s", run: fn _ -> :ok end, fix: nil, paths: ["ops/ansible/**"]}

    assert Gatehouse.Planner.plan(step, ["README.md", "apps/a/lib/a.ex"], nil) == :skip
  end

  @tag scenario: "verification/FR-083/S2"
  test "one changed file under a declared glob runs the step" do
    step = %Gatehouse.Step{name: "s", run: fn _ -> :ok end, fix: nil, paths: ["ops/ansible/**"]}

    assert Gatehouse.Planner.plan(step, ["README.md", "ops/ansible/site.yml"], nil) == {:run, []}
  end
end
