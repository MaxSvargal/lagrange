## Context

The three steps iterate over all packages. A package's result depends only on its own sources and those of its dependencies.

## Decisions

- The closure hash is the hash of the blob shas of the package and each dependency package, plus the tool version.
- The prepush plan lists a package for a step only if its closure hash has no green result.
- The daily full run on main records a key defect when a package it runs disagrees with the stored result.
- Environment reds of `sobelow` use the existing environment verdict class.
