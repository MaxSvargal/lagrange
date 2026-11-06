# Back-translate: drop the glosses, decode \u{XXXX}, and compare each requirement with the source spec, byte for byte.
use strict; use warnings;
binmode STDOUT, ':encoding(UTF-8)';
sub slurp { open my $f, '<:encoding(UTF-8)', shift or die $!; local $/; <$f> }
sub back { my $t = shift; $t =~ s/ \(Russian "[^"]*", in Cyrillic\)//g; $t =~ s/\\u\{([0-9A-F]{4})\}/chr hex $1/ge; $t }
sub blocks { my %b; for (split /(?=^### Requirement: )/m, shift) { next unless /^### Requirement: `([^`]+)`/; my $id = $1; (my $x = $_) =~ s/\n## .*//s; $x =~ s/\s+\z//; $b{$id} = $x } %b }
my ($delta, $source) = @ARGV;
my %d = blocks(slurp($delta)); my %s = blocks(slurp($source));
my ($same, $diff) = (0, 0);
for my $id (sort keys %d) {
  my $eng = $d{$id};
  my $ok = back($eng) eq $s{$id};
  my $ascii = $eng !~ /[^\x00-\x7F\x{2014}]/;
  my $scen = () = $eng =~ /^#### Scenario/mg;
  printf "%s  scenarios=%d  back-translation identical=%s  no Cyrillic=%s\n", $id, $scen, $ok ? 'yes' : 'NO', $ascii ? 'yes' : 'NO';
  $ok ? $same++ : $diff++;
}
my $unchanged = grep { !exists $d{$_} } keys %s;
print "modified=", scalar(keys %d), " identical=$same drift=$diff; requirements of the source not in the delta (unchanged, already English)=$unchanged\n";
