#!/usr/bin/env bash
# Enforce the module boundaries in docs/ARCHITECTURE.md on Packages/*/Sources.
#   - NightcueSessions, NightcueAudio, NightcueSensing, NightcueUI, NightcuePolicy and
#     NightcueNight never import each other. The app brings them together.
#   - None of those six imports NightcueTestSupport, with one exception: NightcueUI may, for
#     previews, in the first branch of exactly `#if DEBUG` (nested conditions inside are fine).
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
    qw(NightcueSessions NightcueAudio NightcueSensing NightcueUI NightcuePolicy NightcueNight);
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

# The condition is only looked at, not consumed, so nothing later on the line is skipped.
my $directive = qr/\#(?<word>if|elseif|else|endif)\b(?=(?<condition>[^\n]*))/;

my ($scanned, $violations) = (0, 0);

sub check {
    my ($path, $package, $module) = @_;
    open(my $in, '<:encoding(UTF-8)', $path) or die "cannot read $path: $!\n";
    my $code = do { local $/; <$in> } // '';
    close($in);
    $scanned++;

    # Blank out skipped text but keep its newlines, so line numbers stay right.
    $code =~ s{$skip}{ (my $blank = $+{token}) =~ tr/\n//cd; " $blank" }ge;

    # One entry per open #if: true while in the first branch of exactly `#if DEBUG`.
    my @debug;
    while ($code =~ /$directive|(?<![\w.`])import\s+(?:$kind\s+)?`?(?<module>\w+)/g) {
        my ($imported, $word, $condition, $at) = (@+{qw(module word condition)}, $-[0]);
        if (defined $word) {
            if    ($word eq 'if')    { push @debug, $condition =~ /\A\s+DEBUG\s*\z/ ? 1 : 0 }
            elsif ($word eq 'endif') { pop @debug }
            elsif (@debug)           { $debug[-1] = 0 }
            next;
        }
        my $reason;
        if ($imported eq 'NightcueTestSupport' && $isolated{$module}) {
            next if $module eq 'NightcueUI' && grep { $_ } @debug;
            $reason = $module eq 'NightcueUI'
                ? 'NightcueUI may import NightcueTestSupport only inside #if DEBUG'
                : "$module may not import NightcueTestSupport";
        } elsif ($imported ne $module && $isolated{$module} && $isolated{$imported}) {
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
