defmodule Lagrange.Loop.HealthPassDeliveryTest do
  # protects: coding-loop/FR-1915 a host source record, a checkout or the pin of a watched
  # product that green moved past over the bound ago is one delivery:lag:WHAT alert, timed
  # by green's reflog; within the bound, at green, or with no green it is none.
  # protects: coding-loop/FR-12420 the roles it compares are those converge.paths of the checkout names.
  # protects: coding-loop/FR-2134 a lane-gate stamp, the host's own or a check host's, that
  # lacks the host's pin over the bound after the pin moved is one delivery:stamp:HOST alert;
  # a host that does not answer is one on its third pass.
  # protects: coding-loop/FR-12415 a stamp older than the pin is no alert while the roles of
  # both commits are the same.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.HealthPass

  @role "packages/lagrange_host/priv/ansible/roles/loop_host/files/gate"
  @paths "packages/lagrange_host/priv/ansible/converge.paths"
  @t0 ~U[2026-11-29 12:00:00Z]
  @green "refs/remotes/origin/green"

  setup %{dir: dir} do
    root = Path.join(dir, "lagrange")
    File.mkdir_p!(root)
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["config", "core.logAllRefUpdates", "true"])
    paths = Path.join(root, @paths)
    File.mkdir_p!(Path.dirname(paths))
    File.cp!(Path.expand("../../#{@paths}"), paths)
    git!(root, ["add", @paths])
    old = commit!(root, "a", -600)
    mid = commit!(root, "b", -180)
    new = commit!(root, @role, -60)
    green!(root, old, -590)
    green!(root, mid, -150)
    green!(root, new, -30)
    source = Path.join(dir, "lagrange-source")
    File.write!(source, "commit #{old}\nref main\ntags all\n")
    {:ok, root: root, source: source, old: old, mid: mid, new: new}
  end

  defp at(minutes), do: @t0 |> DateTime.add(minutes * 60) |> DateTime.to_iso8601()

  defp commit!(root, name, minutes) do
    File.mkdir_p!(Path.dirname(Path.join(root, name)))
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

  defp host_repo!(ctx, pin, minutes) do
    repo = Path.join(ctx.dir, "host")
    File.mkdir_p!(repo)
    git!(repo, ["init", "-q", "-b", "main"])
    lock!(repo, ctx.old, -600)
    lock!(repo, pin, minutes)
    commit!(repo, "later", -5)
    repo
  end

  defp lock!(repo, pin, minutes) do
    product!(repo, "host", pin)
    git!(repo, ["add", "mix.lock"])
    commit!(repo, "note#{minutes}", minutes)
  end

  defp stamped(ctx, stamp, opts) do
    file = Path.join(ctx.dir, "lagrange-gate.stamp")
    File.write!(file, "commit #{stamp}\n")
    {repo, opts} = Keyword.pop(opts, :host_repo)
    {hosts, opts} = Keyword.pop(opts, :hosts, [])

    Keyword.merge(
      [
        log: Path.join(ctx.dir, "none.tsv"),
        units: nil,
        now: @t0,
        delivery: ctx.root,
        source: ctx.source,
        config: [health: [host_repo: repo]],
        stamps: [file: file, hosts: hosts, ssh: Path.join(ctx.dir, "ssh")]
      ],
      opts
    )
  end

  defp stamps(ctx, stamp, opts) do
    ctx
    |> stamped(stamp, opts)
    |> HealthPass.findings()
    |> Enum.filter(&String.starts_with?(&1.key, "delivery:stamp:"))
  end

  defp own do
    {:ok, host} = :inet.gethostname()
    "delivery:stamp:#{host}"
  end

  @tag scenario: "coding-loop/FR-2134/S1"
  test "a stamp without the pin the host took 90 minutes ago is one alert until it holds it",
       ctx do
    repo = host_repo!(ctx, ctx.new, -90)
    pass = fn stamp -> HealthPass.run(ctx.root, stamped(ctx, stamp, host_repo: repo)) end
    key = "alert:" <> own()

    first = pass.(ctx.mid)
    assert key in first.opened
    assert %{cause: cause, act: act} = Enum.find(first.findings, &(&1.key == own()))

    for part <- [
          own() |> String.split(":") |> List.last(),
          short(ctx.mid),
          short(ctx.new),
          "90 min"
        ],
        do: assert(cause =~ part)

    assert act =~ "mix host.converge --tags lane_gate"
    refute key in pass.(ctx.mid).opened
    assert key in pass.(ctx.new).resolved
  end

  defp short(sha), do: String.slice(sha, 0, 9)

  @tag scenario: "coding-loop/FR-2134/S2"
  test "a pin taken 30 minutes ago, or a stamp at the pin, gives nothing", ctx do
    repo = host_repo!(ctx, ctx.new, -30)
    assert stamps(ctx, ctx.mid, host_repo: repo) == []
    assert stamps(ctx, ctx.new, host_repo: repo, now: DateTime.add(@t0, 3 * 3600)) == []
    assert [_] = stamps(ctx, ctx.mid, host_repo: repo, now: DateTime.add(@t0, 3 * 3600))
  end

  @tag scenario: "coding-loop/FR-12415/S1"
  test "a pin that changed no role gives nothing: the scripts are the pin's own", ctx do
    code = commit!(ctx.root, "code", -50)
    repo = host_repo!(ctx, code, -90)
    assert stamps(ctx, ctx.new, host_repo: repo) == []
    assert [%{cause: cause}] = stamps(ctx, ctx.mid, host_repo: repo)
    assert cause =~ short(ctx.mid)
  end

  @tag scenario: "coding-loop/FR-12420/S1"
  test "the roles are those converge.paths of the checkout names", ctx do
    code = commit!(ctx.root, "code", -50)
    repo = host_repo!(ctx, code, -90)
    File.write!(Path.join(ctx.root, @paths), "code\n")
    assert [_] = stamps(ctx, ctx.new, host_repo: repo)
  end

  @tag scenario: "coding-loop/FR-12415/S2"
  test "a stamp the checkout does not know stays an alert", ctx do
    repo = host_repo!(ctx, ctx.new, -90)
    assert [_] = stamps(ctx, String.duplicate("d", 40), host_repo: repo)
  end

  @tag scenario: "coding-loop/FR-2134/S3"
  test "a check host is read through its usage, a silent one alerts on its third pass", ctx do
    repo = host_repo!(ctx, ctx.new, -90)

    File.write!(Path.join(ctx.dir, "ssh"), """
    #!/bin/sh
    case "$*" in
      *"quiet lagrange-lane-gate") [ -e "#{ctx.dir}/up" ] || { echo "connect timed out" >&2; exit 255; }
        echo "scripts of lagrange #{ctx.new} (/x)" ;;
      *"told lagrange-lane-gate") echo "usage: scripts of lagrange #{ctx.mid} (/x)" >&2; exit 64 ;;
    esac
    """)

    File.chmod!(Path.join(ctx.dir, "ssh"), 0o755)

    pass = fn ->
      ctx
      |> stamps(ctx.new, host_repo: repo, hosts: ["told", "quiet"])
      |> Enum.map(&String.replace_prefix(&1.key, "delivery:stamp:", ""))
    end

    assert pass.() == ["told"]
    assert pass.() == ["told"]
    assert pass.() == ["told", "quiet"]

    assert [_, %{cause: cause}] = stamps(ctx, ctx.new, host_repo: repo, hosts: ["told", "quiet"])
    assert cause =~ "unknown"

    File.write!(Path.join(ctx.dir, "up"), "")
    assert pass.() == ["told"]
    File.rm!(Path.join(ctx.dir, "up"))
    assert pass.() == ["told"]
  end

  @tag scenario: "coding-loop/FR-2134/S4"
  test "with no host repository the pin and its time are the source record's", ctx do
    File.write!(ctx.source, "commit #{ctx.new}\nref main\n")
    File.touch!(ctx.source, DateTime.to_unix(@t0) - 2 * 3600)

    assert [%{key: key, cause: cause}] = stamps(ctx, ctx.mid, [])
    assert key == own()
    assert cause =~ short(ctx.mid)
    assert cause =~ short(ctx.new)

    File.rm!(ctx.source)
    assert stamps(ctx, ctx.mid, []) == []
  end
end
