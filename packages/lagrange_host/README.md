# LagrangeHost

A product's production host, run from the product's own data:

- `priv/ansible/roles`: the neutral Ansible roles (base, firewall, accounts,
  databases, backups, gateway and the rest). A role names no product.
- `priv/ansible/molecule`: the Molecule scenarios for those roles.
- `priv/bin`: `release.sh`, `bootstrap.sh` and `pg-upgrade.sh`.
- `LagrangeHost`: reads the product's `ops/host.exs` and builds the
  `ansible-playbook` command, the product's roles first and the package's
  second, so a product role shadows a package role of the same name.
- `mix host.converge [--check] [-- args]`: runs that command.

The library reads no application environment.

## License

MIT. See `LICENSE`.
