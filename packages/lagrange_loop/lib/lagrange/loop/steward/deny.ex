defmodule Lagrange.Loop.Steward.Deny do
  @moduledoc """
  The steward's fixed deny list (`coding-loop/FR-368`, design D4), in code
  and never read from the policy: a policy cannot widen it, and widening it
  is a change to this module, approved by the owner. It names a row of a
  production host; product behaviour (a change of level `product`, of
  `blast_radius: critical`, or whose contract names an app that is not the
  platform's); money, stock, tenants and security (by capability and path
  words); and a lane that edits a guard path. Author = approver is
  `Lagrange.Loop.Steward.Authorship`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Contract, Metadata}
  alias Lagrange.Loop.Steward.Authorship

  @production ~r/\bprod(uction)?\b/i
  @platform ~r/^(lagrange|gatehouse)/
  @sensitive ~w(money payment payments billing invoice invoices price pricing cash ledger
                stock inventory warehouse tenant tenants tenancy multitenancy security auth
                authentication authorization secret secrets credential credentials
                permission permissions firewall)
  @guards [
    ".gatehouse.exs",
    "config/readonly_paths.txt",
    "openspec/config.yaml",
    "openspec/guards.txt",
    ".claude/hooks/",
    ".githooks/",
    "ops/lib/gates/",
    "packages/lagrange_loop/lib/lagrange/loop/steward"
  ]

  @doc "The kind and text of what the deny list names in `action` on `trigger` in `root`, or nil."
  @spec denied(atom(), map(), Path.t()) :: {String.t(), String.t()} | nil
  def denied(action, trigger, root), do: production(trigger) || work(action, trigger, root)

  defp production(trigger) do
    Enum.find_value(~w(host target env stage), fn field ->
      value = trigger[field]

      if is_binary(value) and value =~ @production,
        do:
          {"production",
           "#{trigger["id"]} names the production #{field} #{value}; the steward never acts there"}
    end)
  end

  defp work(:approve, %{"change" => change}, root) when is_binary(change),
    do: change(change, working_tree(root, change))

  defp work(:land, trigger, root) do
    base = Authorship.base(trigger, root)

    Enum.find_value(Authorship.branches(trigger), fn branch ->
      paths = git(root, ["diff", "--name-only", "#{base}...#{branch}"])

      guard(branch, paths) || words("the lane #{branch}", paths) ||
        Enum.find_value(changes(root, base, branch), fn change ->
          change(change, on_branch(root, branch, change))
        end)
    end)
  end

  defp work(_action, _trigger, _root), do: nil

  # A change read through `read`, a file of its directory to `{:ok, text}`, and
  # `list`, a directory of it to the names in it.
  defp change(name, {read, list}) do
    meta = with {:ok, text} <- read.(".openspec.yaml"), {:ok, m} <- Metadata.parse(text), do: m
    meta = if is_map(meta), do: meta, else: %{}

    contract =
      with {:ok, text} <- read.("contract.yaml"),
           {:ok, c} <- Contract.parse(text),
           do: c,
           else: (_ -> %{scenarios: [], keys: %{}})

    level = Metadata.text(meta, "level") || to_string(contract.keys["level"] || "")
    apps = contract.scenarios |> Enum.map(& &1.app) |> Enum.reject(&is_nil/1) |> Enum.uniq()
    foreign = Enum.reject(apps, &(&1 =~ @platform))

    cond do
      level == "product" or foreign != [] ->
        {"product behaviour",
         "#{name} changes product behaviour (level #{level}, apps #{Enum.join(apps, ", ")}); " <>
           "the person approves it"}

      Metadata.text(meta, "blast_radius") == "critical" ->
        {"product behaviour", "#{name} has blast_radius critical; the person approves it"}

      true ->
        words(name, list.("specs") ++ resources(contract))
    end
  end

  defp resources(contract),
    do: for(r <- List.wrap(contract.keys["resources"]), is_binary(r), do: r)

  defp words(what, names) do
    hit =
      Enum.find(names, fn name ->
        name
        |> String.downcase()
        |> String.split(~r/[^a-z]+/, trim: true)
        |> Enum.any?(&(&1 in @sensitive))
      end)

    if hit,
      do:
        {"money, stock, tenants or security",
         "#{what} touches #{hit}; money, stock, tenants and security are the person's"}
  end

  defp guard(branch, paths) do
    case Enum.find(paths, fn path -> Enum.any?(@guards, &String.starts_with?(path, &1)) end) do
      nil -> nil
      path -> {"guard", "the lane #{branch} edits the guard path #{path}; the person lands it"}
    end
  end

  defp changes(root, base, branch) do
    root
    |> git([
      "log",
      "--no-merges",
      "--format=%(trailers:key=Change,valueonly)",
      "#{base}..#{branch}"
    ])
    |> Enum.uniq()
  end

  defp working_tree(root, change) do
    dir = Path.join([root, "openspec/changes", change])

    list = fn sub ->
      case File.ls(Path.join(dir, sub)) do
        {:ok, names} -> names
        _ -> []
      end
    end

    {&File.read(Path.join(dir, &1)), list}
  end

  defp on_branch(root, branch, change) do
    dir = "#{branch}:openspec/changes/#{change}/"

    read = fn file ->
      case System.cmd("git", ["show", dir <> file], cd: root, stderr_to_stdout: true) do
        {out, 0} -> {:ok, out}
        _ -> :error
      end
    end

    {read, &git(root, ["ls-tree", "--name-only", dir <> &1 <> "/"])}
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> out |> String.split("\n", trim: true) |> Enum.map(&String.trim/1)
      _ -> []
    end
  end
end
