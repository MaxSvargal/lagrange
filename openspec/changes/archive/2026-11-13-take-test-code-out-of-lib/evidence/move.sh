#!/usr/bin/env bash
# Moves each package's test code from lib/ to test_kit/ (testing/FR-928) and
# rewrites the paths that name it. Rerunnable: a file already moved is skipped,
# a path already rewritten matches nothing. Run from the repository root.
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
cd "$root"
change=openspec/changes/take-test-code-out-of-lib
packages=(lagrange_engine lagrange_test_kit_web lagrange_kernel lagrange_hosting lagrange_resource lagrange_storage)

moved=()
for package in "${packages[@]}"; do
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    dest=${file/\/lib\//\/test_kit\/}
    mkdir -p "$(dirname "$dest")"
    git mv "$file" "$dest"
    moved+=("$dest")
    baseline="packages/$package/surface.baseline"
    [ -f "$baseline" ] && sed -i '' "s#${file#packages/$package/}#${dest#packages/$package/}#g" "$baseline"
  done < <(grep -rlE '^if Mix\.env\(\) *== *:test' "packages/$package/lib" 2>/dev/null | sort || true)
done
echo "moved ${#moved[@]} file(s)"

rewrite() {
  local file=$1 from=$2 to=$3
  sed -i '' "s#$from#$to#g" "$file"
}

rewrite .gatehouse.exs 'packages/\*/lib/lagrange/test_kit/\*\*/\*.ex' 'packages/*/test_kit/**/*.ex'
rewrite .gatehouse.exs 'packages/\[^/\]+/lib/lagrange/test_kit/' 'packages/[^/]+/test_kit/'
rewrite ops/lib/kit_surface.ex 'packages/\*/lib/lagrange/test_kit/test.ex' 'packages/*/test_kit/lagrange/test_kit/test.ex'
# Source rules skip test_kit/, so the port fake needs no pipeline_readers permit.
sed -i '' '\#"packages/lagrange_engine/\(lib/lagrange/engine\|test_kit/lagrange/engine\)/port/fake.ex",#d' ops/seams.exs
rewrite ops/baselines/old_names.tsv 'packages/lagrange_engine/lib/lagrange/test_kit/generated_app.ex' 'packages/lagrange_engine/test_kit/lagrange/test_kit/generated_app.ex'
rewrite docs/agents/testing-pipelines.md 'packages/lagrange_engine/lib/lagrange/test_kit/examples/formatter.ex' 'packages/lagrange_engine/test_kit/lagrange/test_kit/examples/formatter.ex'
rewrite packages/lagrange_engine/lib/lagrange/engine/gate_answers.ex '"lib/lagrange/test_kit/\*\*/\*.ex"' '"test_kit/**/*.ex"'
rewrite packages/lagrange_engine/lib/lagrange/engine/gate_answers.ex '"/lib/lagrange/test_kit/"' '"/test_kit/"'
rewrite packages/lagrange_engine/lib/lagrange/engine/explain.ex '~r{/lib/lagrange/test_kit/}' '~r{/test_kit/}'

for package in "${packages[@]}"; do
  mix="packages/$package/mix.exs"
  grep -q '"test_kit"' "$mix" || sed -i '' 's#defp elixirc_paths(:test), do: \["lib", #defp elixirc_paths(:test), do: ["lib", "test_kit", #' "$mix"
  grep -qE 'files: ~w\(lib test_kit' "$mix" || sed -i '' 's#files: ~w(lib #files: ~w(lib test_kit #' "$mix"
  formatter="packages/$package/.formatter.exs"
  [ -f "$formatter" ] || continue
  grep -q test_kit "$formatter" && continue
  sed -i '' -e 's#{config,dev,lib,test}#{config,dev,lib,test_kit,test}#' \
    -e 's#{config,lib,test}#{config,lib,test_kit,test}#' \
    -e 's#"{lib,test}/\*\*#"{lib,test_kit,test}/**#' \
    -e 's#"lib/\*\*/\*.{ex,exs}", #"lib/**/*.{ex,exs}", "test_kit/**/*.{ex,exs}", #' "$formatter"
done

# The table task 1.1 asks for: each moved file, its modules, and what names
# them outside the moved files and the test trees.
table="$change/files.tsv"
{
  printf 'file\tmodules\tcallers outside test\n'
  for file in $(git ls-files 'packages/*/test_kit/**/*.ex' | sort); do
    modules=$(grep -oE '^\s*defmodule [A-Z][A-Za-z0-9_.]+' "$file" | awk '{print $2}' | tr '\n' ' ' | sed 's/ $//')
    callers=""
    for module in $modules; do
      pattern="(^|[^A-Za-z0-9_.])${module//./\\.}(\\.[a-z_]|[^A-Za-z0-9_.]|\$)"
      hits=$(grep -rlE "$pattern" packages/*/lib ops/lib dev 2>/dev/null | grep -v '/test_kit/' | sort -u | tr '\n' ' ' || true)
      [ -n "$hits" ] && callers="$callers$module: $hits; "
    done
    printf '%s\t%s\t%s\n' "$file" "$modules" "${callers:-none}"
  done
} > "$table"
echo "wrote $table"
