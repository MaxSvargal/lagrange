#!/usr/bin/env perl
# The guard of one queued heavy run (testing/FR-1355, design D2 to D4):
#
#   perl heavy_guard.pl RECORD PATH ARGS...
#
# Runs PATH ARGS... in its own process group. Its own command line holds the
# command's words, so a kill by pattern (`pkill -f`) reaches it too. On TERM,
# INT, HUP or QUIT it appends one line to RECORD, tab-separated:
#
#   SIGNAME  SENDER_PID  SENDER_ARGS  SENDER_CWD
#
# (`gone` for what the system no longer shows), passes the signal to the
# command's group and to every process under the guard, those in groups of
# their own too, as a BEAM's port programs are (testing/FR-1502), KILLs them
# and whatever they started 10 seconds on, and exits with 128 plus the
# first signal's number whatever the command's own status. Without a signal it
# exits with the command's status, 128 plus the signal for a command a signal
# ended.
#
# The command runs under a seccomp filter that answers kill(-1, SIG) with
# EPERM (testing/FR-1635): no process of the run signals every process of the
# account. Where the filter cannot be installed on Linux the command runs
# without it, with one line on stderr saying why; other systems have no
# filter to install and say nothing.
use strict;
use warnings;
use POSIX ();

my %prctl = (x86_64 => 157, aarch64 => 167);
my %kill_nr = (x86_64 => 62, aarch64 => 129);
my %audit_arch = (x86_64 => 0xC000003E, aarch64 => 0xC00000B7);

# struct sock_filter: u16 code, u8 jt, u8 jf, u32 k.
sub op { pack 'S C C L', @_ }

# 0 arch; 1 other arch: allow; 2 nr; 3 kill: check; 4 x32 kill: check, else
# allow; 5 low word of the pid; 6 -1: refuse; 7 refuse; 8 allow.
sub filter {
  my ($machine) = @_;
  my $nr = $kill_nr{$machine};
  my $x32 = $machine eq 'x86_64' ? $nr | 0x40000000 : $nr;
  return join '',
    op(0x20, 0, 0, 4),
    op(0x15, 0, 6, $audit_arch{$machine}),
    op(0x20, 0, 0, 0),
    op(0x15, 1, 0, $nr),
    op(0x15, 0, 3, $x32),
    op(0x20, 0, 0, 16),
    op(0x15, 0, 1, 0xFFFFFFFF),
    op(0x06, 0, 0, 0x00050000 | POSIX::EPERM()),
    op(0x06, 0, 0, 0x7fff0000);
}

# 1 when installed, else the reason.
sub shield {
  my $machine = (POSIX::uname())[4];
  return "no seccomp filter for $machine" unless $prctl{$machine};
  my $program = filter($machine);
  my $fprog = pack 'S x6 J', length($program) / 8, unpack('J', pack('P', $program));
  syscall($prctl{$machine}, 38, 1, 0, 0, 0) == 0 or return "no_new_privs: $!";
  syscall($prctl{$machine}, 22, 2, $fprog, 0, 0) == 0 or return "seccomp: $!";
  return 1;
}

my ($record, $path, @args) = @ARGV;
die "usage: heavy_guard.pl RECORD PATH [ARGS...]\n" unless defined $path;

my $grace = 10;
my %number = (
  TERM => POSIX::SIGTERM(),
  INT  => POSIX::SIGINT(),
  HUP  => POSIX::SIGHUP(),
  QUIT => POSIX::SIGQUIT()
);

my $guard = $$;
my $child = 0;
my $first;
my $killed = 0;
# Every process seen under the guard since the first signal: one whose parent
# ends is no longer under it, yet is still the run's.
my %tree;

sub field {
  my ($text) = @_;
  return 'gone' unless defined $text && length $text;
  $text =~ s/[\t\r\n\0]+/ /g;
  $text =~ s/^\s+|\s+$//g;
  return length $text ? $text : 'gone';
}

# The sender's command line and working directory, read at once: it may exit
# in microseconds, as `pkill` does.
sub sender {
  my ($pid) = @_;
  return ('gone', 'gone') unless $pid && $pid =~ /^\d+$/;

  if (open my $fh, '<', "/proc/$pid/cmdline") {
    local $/;
    my $args = <$fh>;
    close $fh;
    $args =~ s/\0/ /g if defined $args;
    return (field($args), field(readlink "/proc/$pid/cwd"));
  }

  my $args = `ps -ww -o args= -p $pid 2>/dev/null`;
  my $lsof = `lsof -a -p $pid -d cwd -Fn 2>/dev/null`;
  my ($cwd) = defined $lsof ? $lsof =~ /^n(.*)$/m : ();
  return (field($args), field($cwd));
}

# The live processes under PIDS, PIDS included, from one `ps` of the system.
sub under {
  my @from = grep { $_ } @_;
  return () unless @from;
  local ($?, $!);
  my $ps = open(my $fh, '-|', 'ps', '-A', '-o', 'pid=', '-o', 'ppid=') or return ();
  my (%children, %live);
  while (my $row = <$fh>) {
    my ($pid, $ppid) = split ' ', $row;
    next unless defined $ppid;
    $live{$pid} = 1;
    push @{ $children{$ppid} }, $pid;
  }
  close $fh;
  my (%seen, @todo);
  @todo = grep { $live{$_} } @from;
  while (@todo) {
    my $pid = shift @todo;
    next if $seen{$pid}++;
    push @todo, @{ $children{$pid} || [] };
  }
  delete @seen{ $ps, $guard };
  return keys %seen;
}

sub remember { $tree{$_} = 1 for under($child, keys %tree); }

sub caught {
  my ($name, $info) = @_;
  # A signal that reached the child before its exec ends it as the default would.
  POSIX::_exit(128 + $number{$name}) if $$ != $guard;

  my $pid = ref $info eq 'HASH' ? $info->{pid} : undef;
  my ($args, $cwd) = sender($pid);

  if (open my $out, '>>', $record) {
    print $out join("\t", "SIG$name", field($pid), $args, $cwd), "\n";
    close $out;
  }

  $first = $number{$name} unless defined $first;
  remember();
  kill $name, -$child if $child;
  kill $name, keys %tree if %tree;
  alarm $grace unless $killed;
}

sub kill_group {
  $killed = 1;
  remember();
  kill 'KILL', -$child if $child;
  kill 'KILL', keys %tree if %tree;
}

sub left { ($child && kill(0, -$child)) || grep { kill 0, $_ } keys %tree }

my $blocked = POSIX::SigSet->new(values %number);
my $before = POSIX::SigSet->new;
POSIX::sigprocmask(POSIX::SIG_BLOCK(), $blocked, $before);

# Perl passes the sender only to an immediate handler (`safe(0)`). The guard
# waits in `waitpid` all the time, so a handler runs between system calls,
# never inside an allocation; the handler masks the four signals and ALRM, so
# no handler interrupts another.
my $masked = POSIX::SigSet->new(values %number, POSIX::SIGALRM());

for my $name (keys %number) {
  my $action = POSIX::SigAction->new(\&caught, $masked, POSIX::SA_SIGINFO());
  $action->safe(0);
  POSIX::sigaction($number{$name}, $action) or die "heavy guard: sigaction $name: $!\n";
}

$SIG{ALRM} = \&kill_group;

# The guard is the only process that holds the command's output: it relays
# what the command prints through its own stdout, so the port that reads the
# guard sees end of file when the guard exits, whatever a process the command
# started still holds.
pipe(my $relay_in, my $relay_out) or die "heavy guard: pipe: $!\n";

$child = fork();
die "heavy guard: fork: $!\n" unless defined $child;

if ($child == 0) {
  close $relay_in;
  open(STDOUT, '>&', $relay_out) or POSIX::_exit(126);
  open(STDERR, '>&', $relay_out) or POSIX::_exit(126);
  close $relay_out;
  POSIX::setpgid(0, 0);
  POSIX::sigprocmask(POSIX::SIG_SETMASK(), $before);
  my $shielded = shield();
  print STDERR "heavy guard: runs unshielded: $shielded\n"
    unless $shielded eq '1' || $^O ne 'linux';
  { no warnings 'exec'; exec { $path } $path, @args; }
  print STDERR "heavy guard: cannot run $path: $!\n";
  POSIX::_exit(127);
}

close $relay_out;
POSIX::setpgid($child, $child);
POSIX::sigprocmask(POSIX::SIG_SETMASK(), $before);

$SIG{PIPE} = sub {
  kill 'KILL', -$child;
  POSIX::_exit(141);
};

# Copies what the command printed to stdout until the guard's own deadline
# (seconds from now, or none) or end of file; 1 when end of file came.
my $eof = 0;
sub relay {
  my ($until) = @_;
  while (!$eof && (!defined $until || time() < $until)) {
    my $rin = '';
    vec($rin, fileno($relay_in), 1) = 1;
    my $ready = select($rin, undef, undef, 0.1);
    next unless $ready && $ready > 0;
    my $read = sysread($relay_in, my $buffer, 65536);
    if (!defined $read) { next if $!{EINTR} || $!{EAGAIN}; $eof = 1; last; }
    if ($read == 0) { $eof = 1; last; }
    my $at = 0;
    while ($at < $read) {
      my $wrote = syswrite(STDOUT, $buffer, $read - $at, $at);
      if (!defined $wrote) { next if $!{EINTR}; POSIX::_exit(141); }
      $at += $wrote;
    }
  }
}

my $status;
while (1) {
  relay(time() + 1) unless $eof;
  select(undef, undef, undef, 0.05) if $eof;
  my $reaped = waitpid($child, POSIX::WNOHANG());
  if ($reaped == $child) { $status = $?; last; }
  if ($reaped == -1 && !$!{EINTR}) { $status = 255 << 8; last; }
}

# The command ended: what it printed last, then its group.
relay(time() + 1);
remember();
unless ($killed) {
  kill 'TERM', -$child;
  kill 'TERM', keys %tree if %tree;
  alarm $grace;
}
until ($killed || !left()) { select(undef, undef, undef, 0.1); }
close $relay_in;

if (defined $first) { POSIX::_exit(128 + $first); }

POSIX::_exit($status & 127 ? 128 + ($status & 127) : $status >> 8);
