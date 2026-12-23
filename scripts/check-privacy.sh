#!/usr/bin/env bash
# Enforce CLAUDE.md hard rule 10: nothing leaves the phone. The reasons are in the ws0 log, D42.
#   - Swift outside tests: no networking, web views or web addresses, no links to other devices, no pasteboard
#     or share sheets, no logging (except in Tools/ and Spikes/), no recording audio to files, no speech
#     recognition, no iCloud or CloudKit, no file protection other than the default.
#   - Entitlements, plists and the Xcode project: no iCloud, no other default file protection, no packages
#     from the internet.
#   - No sound files outside NightcueAudio's sources, and no data files except made-up nights in
#     Fixtures/nights/*.json: they could be recordings or data from a real night.
#   - Every file, tests and documents too: no Apple team ID. It is never printed: CI logs are public.
# Comments may name anything except a team ID. Text inside strings counts as code, which is the safe side.
# It can't see raw samples written as plain data, an address put together from pieces, or code that isn't Swift.
#
# In a git checkout it reads every file that git does not ignore, elsewhere every file. With --commit it reads
# the files and the message of that commit instead, as git has them.
#
# Usage: scripts/check-privacy.sh [--commit <commit>] [root]     (default: this repo)
# Exit:  0 clean, 1 violation (printed as file:line), 2 could not check
set -euo pipefail

commit=""
if [ "${1:-}" = "--commit" ]; then
  commit="${2:?which commit?}"
  shift 2
fi
root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

exec perl - "$root" "$commit" <<'PERL'
use strict;
use warnings;
use File::Find;
use IPC::Open2;

my ($root, $commit) = @ARGV;
$root =~ s{(?<=.)/+\z}{};

# Ten capitals and digits, at least one of each, standing alone.
my $team = qr/(?<![A-Za-z0-9])(?=[A-Z]*[0-9])(?=[0-9]*[A-Z])[A-Z0-9]{10}(?![A-Za-z0-9])/;
# Ten capitals are usually a word, so these count only where a team ID belongs.
my $named_team = qr{
    (?i:development_?team|team_?id) [^\n]{0,40}?
    (?: [=:] | </key>\s*<string> ) \s* ["']? \K [A-Z]{10} (?![A-Za-z0-9])
  | (?<![A-Za-z0-9]) [A-Z]{10} (?= \. (?:com|group|iCloud) \. )
}x;
my $quoted_team = qr/"\K[A-Z]{10}(?=[".])/;
# In file names, and in anything printed, letters alone are enough.
my $maybe_team = qr/(?<![A-Za-z0-9])(?=[0-9]*[A-Z])[A-Z0-9]{10}(?![A-Za-z0-9])/;

# Swift comments (block comments nest), and what can look like it holds one: strings and regex literals.
my $token = qr{
    (?<comment> //[^\n]* | (?&block) )
  | (?&text) | (?&regex)
    (?(DEFINE)
        (?<block>   /\* (?: [^*/]++ | \*(?!/) | /(?!\*) | (?&block) )*+ \*/ )
        (?<text>    (?&raw) | (?&string) )
        (?<inside>  (?: (?&text) | (?&block) | \( (?&inside) \) | [^()"] )*+ )
        (?<escape>  \\\( (?&inside) \) | \\. )
        (?<string>  """ (?: (?&escape) | (?!""") [^\\] )*+ """
                  | "   (?: (?&escape) | [^"\\\n] )*+ " )
        (?<raw>     (?<h>\#++)"""[^\S\n]*\n
                        (?: \\\g{h}\( (?&inside) \) | \\\g{h}. | (?!"""\g{h}) . )*+ """\g{h}
                  | (?<g>\#++)"
                        (?: \\\g{g}\( (?&inside) \) | \\\g{g}. | (?!"\g{g}) [^\n] )*+ "\g{g} )
        (?<regex>   (?<r>\#++)/ .*? /\g{r}
                  | (?<![\w)\]\}"/*]) / (?![\s/*]) (?: \\[^\n] | [^\\/\n] )+ / )
    )
}xs;

my $kind = qr/(?:typealias|struct|class|enum|protocol|actor|let|var|func)/;
my $import = qr/(?<![\w.`])import\s+(?:$kind\s+)?`?/;
my $default = 'UntilFirstUserAuthentication';

my @swift_rules = (
    ['no networking or web views', qr{
        $import (?: Network | NetworkExtension | CFNetwork | FoundationNetworking | MultipeerConnectivity
                  | WebKit | _WebKit_SwiftUI | SafariServices | LinkPresentation )\b
      | \.package \s* \( [^()]* \b url \s* :
      | \b (?:NS|NSMutable)? URL (?:Session|Request|Connection|Download) \w*
      | \b (?: AsyncImage | WKWebView | SFSafariViewController | getaddrinfo | getStreamsToHost ) \b
      | \b socket \s* \(
      | \b (?: [AP]F_INET | sockaddr_in | gethostby | DNSService | (?:NS)?NetService | CFHost ) \w*
      | \b (?: NW(?:Connection|Listener|Browser|Endpoint) | CFSocket | CFHTTP | CFStreamCreatePair ) \w*
    }x],
    # The colon is enough: what follows it may have been taken for a comment.
    ['no web addresses', qr{ (?<!\w) (?i:https?|wss?) : | (?i:https?|wss?):// | "(?i:https?)" }x],
    # A new NSUserActivity is offered to other devices unless told otherwise.
    ['no links to other devices', qr{
        $import (?: WatchConnectivity | CoreBluetooth | GroupActivities ) \b
      | \b (?: WCSession | CBCentralManager | CBPeripheralManager ) \w*
      | \b isEligibleForHandoff \b (?! \s* = \s* false \b )
      | \b NSUserActivity \s* (?: \.init \s* )? \( | \. userActivity \s* \(
    }x],
    ['no pasteboard or share sheets', qr{
        \w* Pasteboard \w* | \. copyable \s* \(
      | $import MessageUI \b
      | \b (?: ShareLink | UIActivityViewController | UIDocumentInteractionController ) \b
    }x],
    ['no recording audio to files, no speech recognition', qr{
        $import Speech\b
      | \b (?: AVAudioRecorder | forWriting | SpeechAnalyzer | SpeechTranscriber ) \b
      | \b (?: ExtAudioFile(?:Create|Write) | AudioFile(?:Create|Write|Initialize)
             | AVAsset(?:Writer|ExportSession) | AVCapture | SFSpeech ) \w*
      | \. (?:readWrite|write)Permission \b
    }x],
    ['no iCloud or CloudKit', qr{
        \b CK[A-Z][a-z]\w*
      | \w* [Uu]biquit \w*
      | \b (?! cloudKitDatabase \s* : \s* \.none \b ) \w* [Cc]loudKit \w*
    }x],
    ['only the default file protection', qr{
        \b (?: completeFileProtection (?!$default\b) \w* | noFileProtection\b )
      | \b (?: FileProtectionType | URLFileProtection ) \b \?? \s* (?: = \s* )? \. (?! complete$default\b ) \w+
      | \b fileProtection \s* = (?!=) \s*+ (?! (?:URLFileProtection)? \.complete$default\b )
      | \w* [Pp]rotection \w* \]? \s* [:=] \s* \. (?:complete|none) \b
      | \b NS(?:URL)?FileProtection (?! (?:Complete$default|Key)\b ) \w+
      | \. complete (?:UnlessOpen|WhenUserInactive) \b
    }x],
);
my @logging_rule = ('no print or logging', qr{
    (?: (?<![\w.]) | \b Swift \s* \. \s* ) (?:print|debugPrint|dump) \s* \(
  | [(,=:] \s* (?:Swift\.)? (?:print|debugPrint|dump) \s* [),;\n]
  | \b (?: NSLog | os_log | os_signpost | OSLog | OSSignpost ) \w* | \b Logger \b
  | \b (?: puts | fputs | printf | vprintf | fprintf ) \s* \( | \b standard(?:Error|Output) \b
}x);

my $sound = qr/\.(?:caf|wav|wave|w64|aif|aiff|aifc|mp3|m4a|m4b|aac|flac|ogg|oga|opus|amr|3gp|au|snd|pcm|raw|mp4|m4v|mov)\z/i;
my $data = qr/\.(?:json|jsonl|ndjson|csv|tsv|xml|store|sqlite|sqlite3|db|realm|dat|bin|xlsx|numbers|zip|gz|tgz|tar)(?:-(?:wal|shm|journal))?\z/i;
my $sound_home = qr{\APackages/Features/Sources/NightcueAudio/};
my $data_home = qr{\AFixtures/nights/[^/]+\.json\z|\.xcassets/(?:.*/)?Contents\.json\z};

my $settings_rule = qr/com\.apple\.(?:developer\.(?:icloud-|ubiquity-|default-data-protection)|iCloud\b)|NSUbiquitous/;

my $violations = 0;

sub without_team { my ($text) = @_; $text =~ s/$maybe_team/<team ID>/g; return $text }

sub report {
    my ($path, $text, $at, $reason) = @_;
    my $line = 1 + (substr($$text, 0, $at) =~ tr/\n//);
    print STDERR without_team("$path:$line: $reason\n");
    $violations++;
}

sub search {
    my ($path, $text, $rule, $reason) = @_;
    while ($$text =~ /$rule/g) { report($path, $text, $-[0], $reason) }
}

# Output of a git command in the root, cut at each separator.
sub git {
    my ($separator, @arguments) = @_;
    open(my $git, '-|', 'git', '-C', $root, @arguments) or die "cannot run git: $!\n";
    binmode $git;
    local $/ = $separator;
    chomp(my @parts = <$git>);
    close($git) or die "git $arguments[0] failed\n";
    return @parts;
}

# Calls the block with the path and the text of every file in the commit, and with its message.
sub each_committed {
    my ($block) = @_;
    my ($id) = git("\n", 'rev-parse', '--verify', '--end-of-options', "$commit^{commit}");
    $block->('commit message', join("\n", git("\n", 'log', '-1', '--format=%B', $id)));

    if ((git("\n", 'cat-file', '-t', $commit))[0] eq 'tag') {
        my $tag = join("\n", git("\n", 'cat-file', 'tag', $commit));
        $block->('tag message', $tag =~ s/\A.*?\n\n//sr);
    }

    my $process = open2(my $from, my $to, 'git', '-C', $root, 'cat-file', '--batch');
    binmode $from;
    for (git("\0", 'ls-tree', '-r', '-z', '--full-tree', $id)) {
        my ($type, $blob, $path) = /\A\d+ (\w+) (\w+)\t(.+)\z/s or die "cannot read the list of files\n";
        next if $type eq 'commit';    # another repo: only its address is in this one
        print {$to} "$blob\n";
        $to->flush;
        my ($size) = (<$from> // '') =~ /\A\w+ blob (\d+)\n\z/ or die "cannot read $path\n";
        my $text = '';
        while (length($text) < $size + 1) {
            read($from, $text, $size + 1 - length($text), length($text)) or die "cannot read $path\n";
        }
        chop $text;
        $block->($path, $text);
    }
    close($to);
    waitpid($process, 0);
    die "git cat-file failed\n" if $?;
}

# Paths from the root. Links to folders are not followed.
sub files {
    my @paths;
    if (-e "$root/.git") {
        @paths = git("\0", qw(ls-files -z --cached --others --exclude-standard));
    } else {
        find({ no_chdir => 1, wanted => sub {
            (my $path = $_) =~ s{\A\Q$root\E/*}{};
            if (-d $_ && $path =~ m{(?:\A|/)(?:\.git|\.build|DerivedData)\z}) { $File::Find::prune = 1; return }
            push @paths, $path unless $path eq 'Config/Local.xcconfig';
        } }, $root);
    }
    my %seen;
    return grep { -f "$root/$_" && !$seen{$_}++ } sort @paths;
}

sub contents {
    my ($path) = @_;
    open(my $in, '<:raw', "$root/$path") or die "cannot read $path: $!\n";
    my $text = do { local $/; <$in> } // '';
    close($in) or die "cannot read $path: $!\n";
    return $text;
}

sub check {
    my ($path, $text) = @_;
    $text =~ tr/\0//d;    # UTF-16 becomes readable
    $text =~ s/\r\n?/\n/g;    # Swift also ends a line, and a comment, at a lone carriage return

    report($path, \$text, 0, 'may be a team ID in the file name') if $path =~ $maybe_team;
    search($path, \$text, $_, 'an Apple team ID') for $team, $named_team;
    report($path, \$text, 0, 'a sound file outside NightcueAudio') if $path =~ $sound && $path !~ $sound_home;
    report($path, \$text, 0, 'a data file, only Fixtures/nights/*.json may hold made-up nights')
        if $path =~ $data && $path !~ $data_home;
    search($path, \$text, qr/XCRemoteSwiftPackageReference|repositoryURL/, 'no packages from the internet')
        if $path =~ /\.pbxproj\z/;
    search($path, \$text, $settings_rule, 'no iCloud, only the default file protection')
        if $path =~ /\.(?:entitlements|plist|pbxproj)\z/;
    return 0 unless $path =~ /\.swift\z/;

    search($path, \$text, $quoted_team, 'may be an Apple team ID');
    return 0 if $path =~ m{\A(?:Packages/[^/]+/)?Tests/};

    # Blank out comments but keep their newlines, so line numbers stay right.
    $text =~ s{$token}{
        my ($all, $comment) = ($&, $+{comment});
        defined $comment ? " " . ($comment =~ tr/\n//cdr) : $all;
    }ge;
    search($path, \$text, $_->[1], $_->[0]) for @swift_rules;
    search($path, \$text, reverse @logging_rule) unless $path =~ m{\A(?:Tools|Spikes)/};
    return 1;
}

my $scanned = 0;
my $done = eval {
    # A warning means that something was not read or not understood.
    local $SIG{__WARN__} = sub { die @_ };
    die "no such folder: $root\n" unless -d $root;
    delete @ENV{ grep { /^GIT_/ } keys %ENV };    # set inside git hooks
    $ENV{GIT_NO_REPLACE_OBJECTS} = 1;             # what is pushed, not a local stand-in
    if ($commit ne '') { each_committed(sub { $scanned += check(@_) }) }
    else               { $scanned += check($_, contents($_)) for files() }
    die "found no Swift files under $root\n" unless $scanned;
    1;
};
unless ($done) {
    print STDERR without_team("check-privacy: could not check: $@");
    exit 2;
}
if ($violations) {
    print STDERR "check-privacy: $violations violation(s)\n";
    exit 1;
}
print "check-privacy: $scanned Swift files outside tests, no violations\n";
PERL
