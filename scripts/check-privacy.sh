#!/usr/bin/env bash
# Enforce CLAUDE.md hard rule 10: nothing leaves the phone. The reasons are in the ws0 log, D42.
#   - Swift outside tests: no networking, web views or web addresses, no links to other devices, no pasteboard
#     or share sheets, no logging (except in Tools/ and Spikes/), no recording audio to files, no speech
#     recognition, no iCloud or CloudKit, no file protection other than the default.
#   - Entitlements, plists and the Xcode project: no iCloud, no other default file protection, no packages
#     from the internet.
#   - Only the kinds of files that this project uses: see $known below. A new kind is added there, on purpose.
#   - No sound files outside NightcueAudio's sources, and no data files except made-up nights in
#     Fixtures/nights/*.json: they could be recordings or data from a real night.
#   - Every file is text, except those sounds and the PNG images of an asset catalogue.
#   - No saved night: three of its keys, as JSON or in a plist, may stand only in made-up nights and in Swift files
#     in a Tests folder. Made-up nights lie before 2026, so a later time in one, or in its name, means that it is real.
#   - Every file, tests and documents too: no Apple team ID, and no identifier of an iPhone. They are never
#     printed: CI logs are public. Apple's command line tools can also name an iPhone by a UUID, so a UUID may stand
#     only in made-up nights and in Swift files in a Tests folder.
#   - No other repo inside this one: nobody would check what is in it.
# Comments may name anything except a team ID, an iPhone's identifier, a UUID or a saved night. Text inside
# strings counts as code, which is the safe side.
#
# It can't see:
#   - real values pasted into a Swift test, or into a document as a table or a list
#   - raw samples written as numbers in Swift
#   - a saved night with other key names, in another notation (YAML, Swift's dump) or in a code such as base64
#   - a part of a night without those three keys, such as sleep stages alone, or a study session
#   - a late date in an unusual spelling
#   - what a sound or an image holds, or whether a night before 2026 is really made up
#   - an identifier in another form: older iPhones have 40 hex digits, just like a commit, and a UUID can be
#     written without hyphens
#   - a real UUID in a Swift test or in a made-up night
#   - an address put together from pieces, or networking in code that isn't Swift
#   - names of branches and tags
#
# In a git checkout it reads every file that git does not ignore, elsewhere every file. With --commit it reads
# the files and the message of that commit instead, as git has them.
#
# Usage: scripts/check-privacy.sh [--commit <commit>] [root]     (default: this repo)
# Exit:  0 clean, 1 violation (printed as file:line), 2 could not check, also when git only warns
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
use Errno;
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

# An iPhone's identifier, as Xcode shows it, also when it is joined to a word.
my $iphone = qr/[A-Fa-f0-9]{8}-[A-Fa-f0-9]{16}/;
my $uuid = qr/[A-Fa-f0-9]{8}(?:-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}/;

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

# Every other kind of file that may be in this repo. Sounds and data files have the rules above.
my $known = qr{
    \. (?: swift | md | sh | py | yml | xcconfig | plist | entitlements | xcprivacy | xcstrings
         | pbxproj | xcscheme | xcworkspacedata ) \z
  | (?:\A|/) (?: LICENSE | \.gitignore | \.gitattributes | \.swift-format ) \z
  | \Ascripts/hooks/pre-push\z
  | \.xcassets/ .* \.png \z
}xs;

# The keys of a saved night as JSON, also inside a string in code or in single quotes, and in a plist.
my $night_name = qr/(?:healthStages|pDeep|cuePlaying)/;
my $night_key = qr{["']$night_name\\*["']\s*: | <key>\s*$night_name\s*</key>}x;
my $made_up_night = qr{\AFixtures/nights/[^/]+\.json\z};
# Tests and made-up nights need such keys, and UUIDs.
my $night_home = qr{$made_up_night|(?:\A|/)Tests/.*\.swift\z}s;
# Core saves a time as seconds since 2001. This is the start of 2026, in UTC.
my $year_2026 = 788_918_400;
my $number = qr/-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?/;
my $late_year = qr/(?:202[6-9]|20[3-9]\d|2[1-9]\d\d|[3-9]\d{3})/;
my $late_date = qr{
    (?<![0-9]) $late_year [-/._] \d{1,2} (?![A-Za-z0-9])
  | (?<![0-9]) \d{1,2} [-/._] $late_year (?![A-Za-z0-9])
  | (?<![0-9]) $late_year (?:0[1-9]|1[0-2]) (?:0[1-9]|[12]\d|3[01]) (?![0-9])
  | \b (?i:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec) [a-z]* \.? \s+ (?:\d{1,2},?\s+)? $late_year \b
}x;

my $settings_rule = qr/com\.apple\.(?:developer\.(?:icloud-|ubiquity-|default-data-protection)|iCloud\b)|NSUbiquitous/;

my $violations = 0;
my $scanned = 0;

# Everything that is printed goes through this.
sub masked {
    my ($text) = @_;
    $text =~ s/$iphone/<iPhone>/g;
    $text =~ s/$uuid/<UUID>/g;
    $text =~ s/$maybe_team/<team ID>/g;
    return $text;
}

sub report {
    my ($path, $text, $at, $reason) = @_;
    my $line = 1 + (substr($$text, 0, $at) =~ tr/\n//);
    print STDERR masked("$path:$line: $reason\n");
    $violations++;
}

sub search {
    my ($path, $text, $rule, $reason) = @_;
    while ($$text =~ /$rule/g) { report($path, $text, $-[0], $reason) }
}

# Reports each time in a made-up night, and in its name, that lies in 2026 or later.
sub search_late_times {
    my ($path, $text) = @_;
    my ($name) = $path =~ m{([^/]+)\.json\z};
    report($path, $text, 0, 'a date in 2026 or later in the file name, so this may be a real night')
        if $name =~ $late_date;
    # Numbers inside other text, such as an identifier, are no times.
    while ($$text =~ /"((?:\\.|[^"\\\n])*)"|($number)/g) {
        my ($string, $value, $at) = ($1, $2, $-[0]);
        if (defined $string) {
            next if $string =~ /\A$uuid\z/;
            $string =~ s{\\/}{/}g;
            $value = $1 if $string =~ /\A\s*($number)\s*\z/;
        }
        report($path, $text, $at, 'a time in 2026 or later, so this may be a real night')
            if defined $value && $value >= $year_2026 || defined $string && $string =~ $late_date;
    }
}

sub report_repo { report($_[0], \'', 0, 'another repo inside this one, which nobody checks') }

# Output of a git command in the root, cut at each separator. A warning is an error too: git may have left
# something out. It is not printed as it is, because it can name a file.
sub git {
    my ($separator, @arguments) = @_;
    open(my $warnings, '+>', undef) or die "cannot make a temporary file: $!\n";
    open(my $stderr, '>&', \*STDERR) or die "cannot keep the error output: $!\n";
    open(STDERR, '>&', $warnings) or die "cannot redirect the error output: $!\n";
    my $started = open(my $git, '-|', 'git', '-C', $root, @arguments);
    my $reason = $!;
    open(STDERR, '>&', $stderr) or die "cannot restore the error output: $!\n";
    die "cannot run git: $reason\n" unless $started;

    binmode $git;
    my @parts;
    {
        local $/ = $separator;
        chomp(@parts = <$git>);
    }
    my $finished = close($git);
    seek($warnings, 0, 0) or die "cannot read what git warned: $!\n";
    my $warning = do { local $/; <$warnings> } // '';
    die "git $arguments[0] failed\n$warning" unless $finished;
    die "git $arguments[0] warned\n$warning" if $warning ne '';
    return @parts;
}

# Checks every file in the commit, and its message.
sub check_commit {
    my ($id) = git("\n", 'rev-parse', '--verify', '--end-of-options', "$commit^{commit}");
    check_text('commit message', join("\n", git("\n", 'log', '-1', '--format=%B', $id)));

    if ((git("\n", 'cat-file', '-t', $commit))[0] eq 'tag') {
        my $tag = join("\n", git("\n", 'cat-file', 'tag', $commit));
        check_text('tag message', $tag =~ s/\A.*?\n\n//sr);
    }

    my $process = open2(my $from, my $to, 'git', '-C', $root, 'cat-file', '--batch');
    binmode $from;
    for (git("\0", 'ls-tree', '-r', '-z', '--full-tree', $id)) {
        my ($type, $blob, $path) = /\A\d+ (\w+) (\w+)\t(.+)\z/s or die "cannot read the list of files\n";
        if ($type eq 'commit') { report_repo($path); next }
        print {$to} "$blob\n";
        $to->flush;
        my ($size) = (<$from> // '') =~ /\A\w+ blob (\d+)\n\z/ or die "cannot read $path\n";
        my $text = '';
        while (length($text) < $size + 1) {
            read($from, $text, $size + 1 - length($text), length($text)) or die "cannot read $path\n";
        }
        chop $text;
        $scanned += check($path, $text);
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
        # Git lists another repo as a commit once it is added, and before that as a folder.
        my %repos = map { /\A160000 [^\t]*\t(.+)\z/s ? ($1 => 1) : () } git("\0", qw(ls-files -z --stage));
        $repos{$_} = 1 for map { m{\A(.+)/\z}s ? $1 : () } @paths;
        report_repo($_) for sort keys %repos;
    } else {
        find({ no_chdir => 1, wanted => sub {
            (my $path = $_) =~ s{\A\Q$root\E/*}{};
            report_repo($1) if $path =~ m{\A(.+)/\.git\z}s;
            if (-d $_ && $path =~ m{(?:\A|/)(?:\.git|\.build|DerivedData)\z}) { $File::Find::prune = 1; return }
            push @paths, $path unless $path eq 'Config/Local.xcconfig';
        } }, $root);
    }
    my %seen;
    return grep { !$seen{$_}++ && is_file($_) } sort @paths;
}

# Whether there is a file to read. Git also lists files that are deleted on disk; any other failure is an error.
sub is_file {
    my ($path) = @_;
    return -f _ if stat "$root/$path";
    return 0 if $!{ENOENT} || $!{ENOTDIR};
    die "cannot read $path: $!\n";
}

sub contents {
    my ($path) = @_;
    open(my $in, '<:raw', "$root/$path") or die "cannot read $path: $!\n";
    my $text = do { local $/; <$in> } // '';
    close($in) or die "cannot read $path: $!\n";
    return $text;
}

# Whether these bytes are text: UTF-8 without control characters.
sub is_text {
    my ($bytes) = @_;
    return $bytes !~ /[\x00-\x08\x0e-\x1f\x7f]/ && utf8::decode($bytes);
}

# What may be in no file, and in no message. Returns the text as it was searched.
sub check_text {
    my ($path, $text) = @_;
    $text =~ tr/\0//d;    # UTF-16 becomes readable
    $text =~ s/\r\n?/\n/g;    # Swift also ends a line, and a comment, at a lone carriage return
    search($path, \$text, $_, 'an Apple team ID') for $team, $named_team;
    search($path, \$text, $iphone, 'the identifier of an iPhone');
    if ($path !~ $night_home) {
        search($path, \$text, $night_key, 'a saved night');
        search($path, \$text, $uuid, 'a UUID, which can be the identifier of an iPhone');
    }
    return $text;
}

sub check {
    my ($path, $bytes) = @_;
    my $text = check_text($path, $bytes);

    report($path, \$text, 0, 'may be a team ID in the file name') if $path =~ $maybe_team;
    report($path, \$text, 0, 'the identifier of an iPhone in the file name') if $path =~ $iphone;
    report($path, \$text, 0, 'a UUID in the file name, which can be the identifier of an iPhone') if $path =~ $uuid;
    if ($path =~ $sound) {
        report($path, \$text, 0, 'a sound file outside NightcueAudio') if $path !~ $sound_home;
    } elsif ($path =~ $data) {
        report($path, \$text, 0, 'a data file, only Fixtures/nights/*.json may hold made-up nights')
            if $path !~ $data_home;
    } elsif ($path !~ $known) {
        report($path, \$text, 0, 'a kind of file that this project does not use');
    }
    my $may_be_bytes = $path =~ $sound && $path =~ $sound_home
        || $path =~ m{\.xcassets/.*\.png\z}s && $bytes =~ /\A\x89PNG\r\n\x1a\n/;
    report($path, \$text, 0, 'a file that is not text') unless $may_be_bytes || is_text($bytes);
    search_late_times($path, \$text) if $path =~ $made_up_night;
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

my $done = eval {
    # A warning means that something was not read or not understood.
    local $SIG{__WARN__} = sub { die @_ };
    die "no such folder: $root\n" unless -d $root;
    delete @ENV{ grep { /^GIT_/ } keys %ENV };    # set inside git hooks
    $ENV{GIT_NO_REPLACE_OBJECTS} = 1;             # what is pushed, not a local stand-in
    if ($commit ne '') { check_commit() }
    else               { $scanned += check($_, contents($_)) for files() }
    die "found no Swift files under $root\n" unless $scanned;
    1;
};
unless ($done) {
    print STDERR masked("check-privacy: could not check: $@");
    exit 2;
}
if ($violations) {
    print STDERR "check-privacy: $violations violation(s)\n";
    exit 1;
}
print "check-privacy: $scanned Swift files outside tests, no violations\n";
PERL
