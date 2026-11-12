## Context

`Gatehouse.SourceCache` keeps one file per scan, named
`<module>-<hash(module, name)>-<hash(scan)>.etf`, rows keyed
`{scan, absolute path}`. `save/0` drops rows of files that are gone and
`drop_superseded/1` removes files of the same module and name under
another hash.

## Decisions

D1. The last hash is `hash({scan, root})`, root from
`Gatehouse.Config.root/0`. Rejected: filtering rows by root on read. The
whole clone file must be decoded first (a 161 MB file is the peak), and
every row of a cloned tree is foreign anyway, so nothing is kept.
Rejected: keeping only rows a run read or wrote. A run that scans a
changed subset would evict the other rows.

D2. `memoized/1,2` and `once/2` hold per-run memo tables, not the cache
directory; they are unchanged.

## Risks

A product whose root differs between invocations (a `:root` override in a
test) gets a separate file per root; `drop_superseded/1` keeps one.
