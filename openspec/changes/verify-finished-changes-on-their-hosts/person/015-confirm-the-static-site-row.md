Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# On dev1, open `/etc/caddy/serve/<domain>.caddy`, the static site you set up by hand, and confirm the inventory row below matches it; then add the row to `ops/ansible/inventory/group_vars/all/loop.yml` of the product and run the converge. {no-behavior: a decision on a real host}

Draft row, to be corrected against the live file (domains, root, encode and the removed header are guesses):

```yaml
lagrange_serve_static_sites:
  - name: <file stem of the live file>
    domains: [<domain>]
    root: <the directory the live file serves>
    encode: [zstd, gzip]
    header_remove: [Server]
    adopt: true   # the live file has no role header; the old text is kept as <name>.caddy.pre-adopt
```

After the converge, `<name>.caddy.pre-adopt` holds your old text and the site answers as before. Task 46.1 of tasks.md.
