#!/usr/bin/env bash
# PreToolUse on Write and Edit: an agent's edit inside an `ash-derived` region,
# or one whose old or new text holds a region marker, is refused
# (testing/FR-1205); `mix openspec.ash.sync` writes those regions.
set -u

input=$(cat)
file=$(jq -r '.tool_input.file_path // ""' <<<"$input")
[ -n "$file" ] && [ -r "$file" ] || exit 0
grep -q 'ash-derived:start' "$file" 2>/dev/null || exit 0

pieces=$(jq -r '[.tool_input.old_string, .tool_input.new_string,
  (.tool_input.edits // [] | .[] | .old_string, .new_string)] | map(select(. != null)) | .[] | @base64' <<<"$input")
content=$(jq -r '.tool_input.content // empty | @base64' <<<"$input")

PIECES="$pieces" CONTENT="$content" perl -MMIME::Base64 -e '
  open(my $f, "<", $ARGV[0]) or exit 0;
  my $text = do { local $/; <$f> };
  my @regions = $text =~ /(<!-- ash-derived:start.*?<!-- ash-derived:end -->)/gs;
  for my $piece (map { decode_base64($_) } split /\n/, $ENV{PIECES}) {
    exit 2 if $piece =~ /ash-derived:/;
    exit 2 if $piece ne "" && grep { index($_, $piece) >= 0 } @regions;
  }
  if ($ENV{CONTENT} ne "") {
    my $content = decode_base64($ENV{CONTENT});
    for my $region (@regions) { exit 2 if index($content, $region) < 0 }
  }
  exit 0;
' "$file"
[ $? -eq 2 ] || exit 0

cat >&2 <<MSG
$file: the edit touches an ash-derived region, which \`mix openspec.ash.sync\`
writes from the resources. Change the resource and run \`mix openspec.ash.sync\`;
edit the text outside the region's markers by hand.
MSG
exit 2
