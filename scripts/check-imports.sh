#!/usr/bin/env bash
# Enforce the module boundaries in docs/ARCHITECTURE.md on Packages/*/Sources.
#   - NightcueSessions, NightcueAudio, NightcueSensing, NightcueUI and NightcuePolicy
#     never import each other.
#   - Sources in Packages/Shared import only Foundation and NightcueCore.
# The build alone does not guarantee this: an undeclared import can compile when the other
# module happens to be built already.
#
# Usage: scripts/check-imports.sh [root]     (default: this repo)
# Exit:  0 clean, 1 violation (printed as file:line), 2 could not check
set -euo pipefail

root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

exec perl - "$root" <<'PERL'
use strict;
use warnings;
use File::Find;

my $root = shift @ARGV;
my %isolated = map { $_ => 1 }
    qw(NightcueSessions NightcueAudio NightcueSensing NightcueUI NightcuePolicy);
my %shared_allowed = map { $_ => 1 } qw(Foundation NightcueCore);

# Comments (Swift block comments nest) and string literals, including quotes inside \( ).
my $skip = qr{
    (?<token>
        //[^\n]*
      | (?&comment)
      | (?<h>\#+)"""  .*?      """\g{h}
      | (?<g>\#+)"    [^\n]*?  "\g{g}
      | (?&string)
    )
    (?(DEFINE)
        (?<comment> /\* (?: [^*/]++ | \*(?!/) | /(?!\*) | (?&comment) )*+ \*/ )
        (?<inside>  (?: (?&string) | (?&comment) | \( (?&inside) \) | [^()"] )*+ )
        (?<escape>  \\\( (?&inside) \) | \\. )
        (?<string>  """ (?: (?&escape) | (?!""") [^\\] )*+ """
                  | "   (?: (?&escape) | [^"\\\n] )*+ " )
    )
}xs;

my $kind = qr/(?:typealias|struct|class|enum|protocol|actor|let|var|func)/;

my ($scanned, $violations) = (0, 0);

sub check {
    my ($path, $package, $module) = @_;
    open(my $in, '<:encoding(UTF-8)', $path) or die "cannot read $path: $!\n";
    my $code = do { local $/; <$in> } // '';
    close($in);
    $scanned++;

    # Blank out skipped text but keep its newlines, so line numbers stay right.
    $code =~ s{$skip}{ (my $blank = $+{token}) =~ tr/\n//cd; " $blank" }ge;

    while ($code =~ /(?<![\w.`])import\s+(?:$kind\s+)?`?(\w+)/g) {
        my ($imported, $at) = ($1, $-[0]);
        my $reason;
        if ($imported ne $module && $isolated{$module} && $isolated{$imported}) {
            $reason = "$module may not import $imported";
        } elsif ($package eq 'Shared' && !$shared_allowed{$imported}) {
            $reason = "Shared sources may import only Foundation and NightcueCore, not $imported";
        }
        next unless defined $reason;
        my $line = 1 + (substr($code, 0, $at) =~ tr/\n//);
        print STDERR "$path:$line: $reason\n";
        $violations++;
    }
}

for my $package (qw(Shared Features)) {
    my $sources = "$root/Packages/$package/Sources";
    unless (-d $sources) {
        print STDERR "check-imports: no such folder: $sources\n";
        exit 2;
    }
    find({ no_chdir => 1, wanted => sub {
        return unless /\.swift\z/ && -f $_;
        my ($module) = substr($_, length($sources)) =~ m{^/+([^/]+)/};
        check($_, $package, $module // '');
    } }, $sources);
}

if ($scanned == 0) {
    print STDERR "check-imports: found no Swift files under $root/Packages\n";
    exit 2;
}
if ($violations) {
    print STDERR "check-imports: $violations violation(s)\n";
    exit 1;
}
print "check-imports: $scanned files, no violations\n";
PERL
