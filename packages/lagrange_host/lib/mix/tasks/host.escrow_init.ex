defmodule Mix.Tasks.Host.EscrowInit do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Creates a product's two escrow keys and its .sops.yaml, once"
  @moduledoc """
  Creates the operator and the recovery age key, each at mode 0600, in a directory outside the
  repository, and writes `.sops.yaml` naming their public keys in the form the `escrow` role
  reads (`deployment/FR-149`). It prints the public keys and where the private files are, and
  never a private key.

      mix host.escrow_init [--keys DIR] [--dry-run] [--json]

  `--keys` defaults to `~/<release>-age`. It refuses, changing nothing, when `.sops.yaml` or a
  key file exists or when `DIR` resolves inside the repository. `--dry-run` prints the commands
  and runs nothing.
  """
  use Mix.Task

  alias LagrangeHost.Report

  @roles ~w(operator recovery)

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [keys: :string] ++ Report.switches())

    root = File.cwd!()
    dir = Path.expand(opts[:keys] || "~/#{LagrangeHost.load(root).release}-age")
    rule = Path.join(root, ".sops.yaml")
    keys = Enum.map(@roles, &{&1, Path.join(dir, "#{&1}.key")})

    cond do
      opts[:dry_run] ->
        commands = for {_, path} <- keys, do: {"age-keygen", ["-o", path]}
        Report.dry_run("host.escrow_init", "this machine", commands, opts, ["writes #{rule}"])

      refusal = refusal(root, dir, rule, keys) ->
        {detail, next} = refusal

        Report.finish(
          "host.escrow_init",
          [Report.item("fail", "escrow_init", detail, next)],
          opts
        )

      true ->
        create(dir, rule, keys, opts)
    end
  end

  defp refusal(root, dir, rule, keys) do
    existing = Enum.find([rule | Enum.map(keys, &elem(&1, 1))], &match?({:ok, _}, File.lstat(&1)))

    cond do
      System.find_executable("age-keygen") == nil ->
        {"age-keygen is not on PATH", "install age, then run mix host.escrow_init"}

      existing ->
        {"#{existing} exists; the escrow's keys are set up once",
         "keep it, or move it away to set up new keys"}

      inside?(dir, root) ->
        {"#{dir} is inside the repository; the private keys stay out of it",
         "mix host.escrow_init --keys DIR"}

      true ->
        nil
    end
  end

  defp inside?(dir, root),
    do: String.starts_with?(real(dir) <> "/", real(root) <> "/")

  defp real(path) do
    if File.dir?(path) do
      {resolved, 0} = System.cmd("pwd", ["-P"], cd: path)
      String.trim(resolved)
    else
      Path.join(real(Path.dirname(path)), Path.basename(path))
    end
  end

  defp create(dir, rule, keys, opts) do
    unless File.dir?(dir) do
      File.mkdir_p!(dir)
      File.chmod!(dir, 0o700)
    end

    publics = Enum.map(keys, &generate/1)
    File.write!(rule, creation_rule(publics), [:exclusive])

    items =
      Enum.map(Enum.zip(keys, publics), fn {{role, path}, public} ->
        Report.item("ok", "#{role}_key", "public #{public}, private #{path}")
      end) ++
        [
          Report.item("ok", "sops_rule", "#{rule} names both public keys; commit it"),
          Report.item(
            "ok",
            "move_offline",
            "move #{Enum.map_join(keys, " and ", &elem(&1, 1))} offline now, each to its own place"
          )
        ]

    Report.finish("host.escrow_init", items, opts)
  end

  defp generate({role, path}) do
    case System.cmd("age-keygen", ["-o", path], stderr_to_stdout: true) do
      {_, 0} ->
        File.chmod!(path, 0o600)

      {out, _} ->
        Mix.raise("host.escrow_init: age-keygen could not write the #{role} key: #{out}")
    end

    {public, 0} = System.cmd("age-keygen", ["-y", path])
    String.trim(public)
  end

  defp creation_rule(publics) do
    """
    creation_rules:
      - path_regex: ops/secrets/.*\\.sops\\.yaml$
        unencrypted_regex: ^digests$
        age: #{Enum.join(publics, ",")}
    """
  end
end
