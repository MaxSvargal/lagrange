defmodule Lagrange.Loop.HealthPassDeliveryTest do
  # protects: coding-loop/FR-1915 a host source record, a checkout or the pin of a watched
  # product that green moved past over the bound ago is one delivery:lag:WHAT alert, timed
  # by green's reflog; within the bound, at green, or with no green it is none.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.HealthPass

  @t0 ~U[2026-11-29 12:00:00Z]
  @green "refs/remotes/origin/green"

  setup %{dir: dir} do
    root = Path.join(dir, "lagrange")
    File.mkdir_p!(root)
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["config", "core.logAllRefUpdates", "true"])
    old = commit!(root, "a", -600)
    mid = commit!(root, "b", -180)
    new = commit!(root, "c", -60)
    green!(root, old, -590)
    green!(root, mid, -150)
    green!(root, new, -30)
    source = Path.join(dir, "lagrange-source")
    File.write!(source, "commit #{old}\nref main\ntags all\n")
    {:ok, root: root, source: source, old: old, mid: mid, new: new}
  end

  defp at(minutes), do: @t0 |> DateTime.add(minutes * 60) |> DateTime.to_iso8601()

  defp commit!(root, name, minutes) do
    File.write!(Path.join(root, name), name)
    git!(root, ["add", name])
    env = [{"GIT_COMMITTER_DATE", at(minutes)}, {"GIT_AUTHOR_DATE", at(minutes)}]
    git!(root, ~w(-c user.name=t -c user.email=t@example.org commit -q -m) ++ [name], env)
    git!(root, ["rev-parse", "HEAD"])
  end

  defp green!(root, sha, minutes),
    do:
      git!(root, ["update-ref", "-m", "fetch", @green, sha], [{"GIT_COMMITTER_DATE", at(minutes)}])

  defp product!(root, name, pin) do
    dir = Path.join(Path.dirname(root), name)
    File.mkdir_p!(dir)

    File.write!(
      Path.join(dir, "mix.lock"),
      ~s(%{\n  "lagrange": {:git, "/srv/git/lagrange.git", "#{pin}", []},\n}\n)
    )

    HealthPass.ticked(dir, 120, @t0)
  end

  defp delivery(ctx, opts \\ []) do
    [
      log: Path.join(ctx.dir, "none.tsv"),
      units: nil,
      now: @t0,
      delivery: ctx.root,
      source: ctx.source
    ]
    |> Keyword.merge(opts)
    |> HealthPass.findings()
    |> Enum.filter(&String.starts_with?(&1.key, "delivery:"))
  end

  @tag scenario: "coding-loop/FR-1915/S1"
  test "a host record and a pin past the bound are one alert each; one within it is none",
       ctx do
    product!(ctx.root, "kernel", ctx.old)
    product!(ctx.root, "resher", ctx.mid)
    File.mkdir_p!(Path.join(ctx.dir, "unwatched"))

    File.write!(
      Path.join([ctx.dir, "unwatched", "mix.lock"]),
      ~s("lagrange": {:git, "u", "#{ctx.old}")
    )

    {:ok, host} = :inet.gethostname()

    findings = delivery(ctx)

    assert findings |> Enum.map(& &1.key) |> Enum.sort() ==
             Enum.sort(["delivery:lag:host:#{host}", "delivery:lag:pin:kernel"])

    pin = Enum.find(findings, &(&1.key == "delivery:lag:pin:kernel"))
    assert pin.cause =~ String.slice(ctx.old, 0, 9)
    assert pin.cause =~ "2026-11-29T09:30:00Z"
    assert pin.evidence == Path.join([Path.dirname(ctx.root), "kernel", "mix.lock"])
    assert pin.act =~ "mix lagrange.upgrade"
  end

  @tag scenario: "coding-loop/FR-1915/S2"
  test "a checkout behind green is timed from green's move past it", ctx do
    git!(ctx.root, ["checkout", "-q", ctx.mid])
    File.write!(ctx.source, "commit #{ctx.new}\n")

    assert delivery(ctx) == []

    assert [%{key: "delivery:lag:checkout:lagrange"}] =
             delivery(ctx, now: DateTime.add(@t0, 91 * 60))
  end

  @tag scenario: "coding-loop/FR-1915/S3"
  test "no green, a wider bound or no delivery root gives no alert", ctx do
    assert delivery(ctx, limits: [delivery_lag_hours: 4]) |> Enum.map(& &1.key) == []
    assert delivery(ctx, delivery: nil) == []
    git!(ctx.root, ["update-ref", "-d", @green])
    assert delivery(ctx) == []
  end
end
