#!/usr/bin/env bash

# ChaiScript integration s1 plb_s2 (2026-12-28): + the Umka s13 stub rule: members only a dropped duplicate copy has become
# NoSuchMethodError/NoSuchFieldError stubs (generator, CHAI_DROPPED_MEMBERS) instead of unresolved findings; stubs are printed.
# ChaiScript integration s1 (2026-12-28, the Berry/Umka/Jolt run check standard): the generator's own exit status is checked
# and it prints "ChaiScript static initializers to run: N" and a random 32 hex key; the host run (own exit status, time
# limit, stdin closed, CR stripped, no retries) must end with exactly two non-empty lines: that key line and "ChaiScript
# static initializers run: N (K left an exception)" where K is the number of "ChaiScript static initializer X left
# exception" reports, after a "ChaiScript program initialized" line. A ChaiScript error, a crash, a nonzero exit, an exit
# from inside an initializer, a timeout, or a missing or fake key/count line fails the module. fail_on_error is ignored: a
# failing module always fails. A file several dependency modules have is the copy Java loads: the order of the JAVA
# module's class path (java-classpath-order.txt next to this script, artifactIds, written by
# llmtools.chaiscript.ChaiScriptJavaClasspathOrderWriter); when the Java class path has none of the modules, the superset
# copy (not a No*/Null*/None* stub, else more functions). A duplicate with no usable order file is a "ChaiScript duplicate
# fallback" and fails the module. The text below describes the program and the host.
# Own converter and runtime (2026-12): the ChaiScript files come from the ChaiScript converter's own XSL (converter/chaiscript),
# and the runtime class files in workchaiscript J2SEForChaiScriptLibraryChaiScriptM are ChaiScript source.
# A project is one program like Goose, Io and Berry: the hand written runtime, the ChaiScript sources of the dependencies
# (META-INF/chaiscript/src of their jars) and this project are copied to one tree and ChaiScriptProgramGenerator writes
# jprogram.chai (class ids, class tables, every file, method dispatchers, field accessors, and stubs for classes of
# dependencies Maven does not add, which are reported). ChaiScript resolves names only when a line runs, so the generator
# checks the program statically (missing classes, unresolved members, undefined functions, argument counts, undeclared
# names, literal keys, int literals without ll and syntax the converter never writes), then the C++ host
# allbinary_chai_check (a chaiscript::ChaiScript engine with the runtime's jx_ natives) parses the whole program (a syntax
# error stops it before anything runs; the error line is mapped back to its file) and runs it: the runtime setup, the
# String literals and every static initializer. An exception a static initializer leaves is reported and reset, not fatal
# (Tier 3, as Hare, GNU Awk and Berry).
# This project's sources are written to <output>/src.
# Arguments: source_dir output_dir object_dir dependency_dir runtime_dir compiler "flags" artifactId fail_on_error
# compiler: the host's C++ source allbinary_chai_check.cpp (build_host.sh next to it builds the host once into a cache
# keyed by the source) or a built allbinary_chai_check.exe; the environment variable CHAI_HOST, when set, names the host
# exe instead; flags: the run's timeout in seconds (CHAI_RUN_TIMEOUT, when set, wins)

set -uo pipefail

export PATH="/usr/local/bin:/usr/bin:/bin:$PATH"
export LC_ALL=C

source_dir="$(cygpath -u "$1")"
output_dir="$(cygpath -u "$2")"
object_dir="$(cygpath -u "$3")"
dependency_dir="$(cygpath -u "$4")"
runtime_dir="$(cygpath -u "$5")"
compiler="$(cygpath -u "${CHAI_HOST:-$6}")"
read -r -a compiler_flags <<< "$7"
artifact="$8"
run_seconds="${CHAI_RUN_TIMEOUT:-${compiler_flags[0]:-120}}"
# CHAI_GENERATOR (probes only): another ChaiScriptProgramGenerator.java
generator="${CHAI_GENERATOR:-G:/mnt/bc/mydev/work/allbinary_src/JavaAsXmlToLanguageLibraryM/src/main/java/org/allbinary/converter/chaiscript/ChaiScriptProgramGenerator.java}"
java_order_file="$(dirname "$0")/java-classpath-order.txt"

if [ ! -d "$source_dir" ]; then
    echo "No ChaiScript sources: $source_dir"
    exit 0
fi
errors=0
problem() {
    echo "ChaiScript $1"
    errors=$((errors + 1))
}
fail_now() {
    echo "ChaiScript $1"
    echo "ChaiScript build failed: $artifact" >&2
    exit 1
}
# The host: built from its source once (a cache keyed by the source and the flags)
case "$compiler" in
    *.cpp)
        host="$(bash "$(dirname "$compiler")/build_host.sh" "$compiler" | tail -1)"
        host="$(cygpath -u "$host" 2>/dev/null || echo "$host")"
        ;;
    *)
        host="$compiler"
        ;;
esac
if [ -z "$host" ] || [ ! -f "$host" ]; then
    fail_now "host not found: ${host:-$compiler}"
fi
rm -rf "$output_dir" "$object_dir"
tree="$object_dir/tree"
mkdir -p "$output_dir/src" "$output_dir/modules/$artifact" "$tree"
cp -R "$source_dir/." "$output_dir/src/"
# The sources again under modules/<artifactId>: all dependency jars are unpacked into one folder, so a class two modules
# have (a platform variant and its No*/Null*/None* stub) is only told apart there
cp -R "$source_dir/." "$output_dir/modules/$artifact/"
cp -R "$runtime_dir/." "$tree/"
if [ -d "$dependency_dir/src" ]; then
    cp -R "$dependency_dir/src/." "$tree/"
fi
# A file several dependency modules have: the copy Java loads (the Java class path order), else the superset copy; the
# members only a dropped copy has go to chaiscript-dropped-members.txt (NoSuchMethodError/NoSuchFieldError stubs)
dropped_file="$object_dir/chaiscript-dropped-members.txt"
: > "$dropped_file"
if [ -d "$dependency_dir/modules" ]; then
    duplicates="$(perl -e '
        use strict;
        my ($modules, $target, $javaorder, $droppedfile) = @ARGV;
        # the members (functions def Class__member, fields of // jfield lines) a dropped copy has and the used copy lacks:
        # ChaiScriptProgramGenerator makes them NoSuchMethodError/NoSuchFieldError stubs instead of failing (CHAI_DROPPED_MEMBERS,
        # the Umka s13 stub rule)
        my %dropped;
        sub defined_members {
            my ($file) = @_;
            my %members;
            open(my $in, "<", $file) or return %members;
            while (my $line = <$in>) {
                if ($line =~ /^def ([A-Za-z0-9_]+?)__([A-Za-z0-9_]+)\(/) { $members{"$1 $2"} = 1; }
                elsif ($line =~ /^\/\/\s*jfield\s+([A-Za-z0-9_]+)\s+(.*)$/) {
                    my $class = $1;
                    $members{"$class field_$_"} = 1 for grep { $_ ne "" } split(/\s+/, $2);
                }
            }
            close($in);
            return %members;
        }
        my %javarank;
        my $javafile = 0;
        my $usable = 0;
        if (open(my $jo, "<", $javaorder)) {
            $javafile = 1;
            my $position = 0;
            while (my $line = <$jo>) {
                $line =~ s/[\r\n]//g;
                $line =~ s/^\s+|\s+$//g;
                next if $line eq "";
                # "# no Java counterpart": every duplicate is language-only (superset rule); the other markers mean the
                # Java class path is unknown or empty: no usable order
                if ($line =~ /^#/) { $usable = 1 if $line =~ /^# no Java counterpart/; next; }
                $usable = 1;
                $javarank{$line . "ChaiScript"} = $position unless exists $javarank{$line . "ChaiScript"};
                # the ChaiScript poms use the polyglot fork X-for-polyglot where Java has the upstream X (microemu-midp,
                # microemu-cldc): the fork copy stands at the place of X
                $javarank{$line . "-for-polyglotChaiScript"} = $position unless exists $javarank{$line . "-for-polyglotChaiScript"};
                $position++;
            }
            close($jo);
            print "ChaiScript java class path order: " . scalar(keys %javarank) . " artifacts\n";
        } else {
            print "ChaiScript java class path order: no file $javaorder\n";
        }
        my %candidates;
        opendir(my $dir, $modules) or exit 0;
        my @names = sort grep { !/^\./ && -d "$modules/$_" } readdir($dir);
        closedir($dir);
        for my $module (@names) {
            my @stack = ("");
            while (@stack) {
                my $relative = shift @stack;
                my $path = $relative eq "" ? "$modules/$module" : "$modules/$module/$relative";
                if (-d $path) {
                    opendir(my $sub, $path) or next;
                    push @stack, map { $relative eq "" ? $_ : "$relative/$_" } grep { !/^\./ } readdir($sub);
                    closedir($sub);
                } elsif ($relative =~ /\.chai$/) {
                    push @{$candidates{$relative}}, $module;
                }
            }
        }
        sub stub { return $_[0] =~ /^(No|Null|None)[A-Z]/ ? 1 : 0; }
        sub members {
            my ($file) = @_;
            open(my $in, "<", $file) or return 0;
            my $count = 0;
            while (my $line = <$in>) { $count++ if $line =~ /^def [A-Za-z_][A-Za-z0-9_]*\(/; }
            close($in);
            return $count;
        }
        for my $relative (sort keys %candidates) {
            my @list = @{$candidates{$relative}};
            next if @list < 2;
            my $old = $list[0];
            for my $module (@list[1..$#list]) {
                my ($a, $b) = (stub($old), stub($module));
                if ($a != $b) {
                    $old = $module if $a;
                } elsif (members("$modules/$module/$relative") > members("$modules/$old/$relative")) {
                    $old = $module;
                }
            }
            if (!$javafile || !$usable) {
                print "ChaiScript duplicate fallback: $relative: no usable java class path order file\n";
            }
            my @ranked = sort { $javarank{$a} <=> $javarank{$b} } grep { exists $javarank{$_} } @list;
            my $best = @ranked ? $ranked[0] : $old;
            my $by = @ranked ? "java class path" : "language-only: superset rule";
            print "ChaiScript duplicate file $relative: using $best (of @list) by $by\n";
            print "ChaiScript duplicate pick differs from the old rule: $relative: class path $best, old rule $old\n" if $best ne $old;
            system("cp", "$modules/$best/$relative", "$target/$relative");
            my %used = defined_members("$modules/$best/$relative");
            for my $module (grep { $_ ne $best } @list) {
                my %other = defined_members("$modules/$module/$relative");
                for my $member (keys %other) { $dropped{$member} = 1 unless exists $used{$member}; }
            }
        }
        if (open(my $out, ">", $droppedfile)) {
            print $out "$_\n" for sort keys %dropped;
            close($out);
        }
        print "ChaiScript duplicate dropped members: " . scalar(keys %dropped) . "\n";
    ' "$dependency_dir/modules" "$tree" "$java_order_file" "$dropped_file")"
    echo "$duplicates"
    fallbacks="$(echo "$duplicates" | grep -c -E '^ChaiScript duplicate fallback:')"
    if [ "$fallbacks" != "0" ]; then
        problem "duplicate: $fallbacks dependency file copies chosen without a usable class path order"
    fi
fi
cp -R "$source_dir/." "$tree/"
echo "ChaiScript files: $(find "$source_dir" -type f -name '*.chai' | wc -l)"

# A deep project folder plus a deep package can pass the Windows 260 character path limit, so the program is made in a
# short temporary copy of the tree
short_tree="$(mktemp -d /tmp/chaiXXXXXX)"
trap 'rm -rf "$short_tree"' EXIT
cp -R "$tree/." "$short_tree/"
cd "$short_tree" || exit 1
# The generator's output goes to a file and its own exit status is checked; it must print the to-run count and the key
generator_status=0
CHAI_DROPPED_MEMBERS="$(cygpath -w "$dropped_file")" java -Xmx2g "$generator" . jprogram.chai > "$object_dir/generator.out" 2>&1 || generator_status=$?
generated="$(tr -d '\r' < "$object_dir/generator.out")"
echo "$generated"
echo "ChaiScript NoSuchMethodError stubs: $(echo "$generated" | grep -c -E "^ChaiScript NoSuchMethodError stub:")"
if [ "$generator_status" != "0" ]; then
    fail_now "generator failed: exit $generator_status"
fi
to_run="$(echo "$generated" | grep -E '^ChaiScript static initializers to run: [0-9]+$' | grep -o -E '[0-9]+$' | head -1)"
run_key="$(echo "$generated" | grep -E '^ChaiScript static initializers key: [0-9a-f]{32}$' | grep -o -E '[0-9a-f]{32}$' | head -1)"
[ -n "$to_run" ] || problem "generator printed no to-run count"
[ -n "$run_key" ] || problem "generator printed no run key"
# The classes the program has, so an optional dependency adder adds only classes no file defines
grep -h -o -E "^// j(class|interface) [A-Za-z0-9_]+" -r --include='*.chai' . | sed 's/^.* //' | sort -u > "$object_dir/defined.txt"
cp jprogram.chai "$object_dir/"

# A class no file of the program defines, a member or virtual method no class of the program has, a function no file
# defines or called with another argument count, an undeclared name, a missing literal, a duplicate function, an int
# literal or syntax the translator never writes: the module fails
findings="$(echo "$generated" | grep -c -E '^ChaiScript (missing class|unresolved|undefined function|arity|undeclared|missing literal|syntax|duplicate function|int literal|converter fallback|findings not shown):')"
errors=$((errors + findings))
# The host parses all of the program (nothing runs on a syntax error, exit 3) and runs it (stdin closed, own exit
# status, time limit, no retries): the runtime setup, the String literals and every static initializer (a ChaiScript error
# exits 1, the host's watchdog 2, the outer time limit 124)
status=0
# The host parses about 4000 lines a second on the build VM, so a very large program (SWT plus MicroEmulator, about
# 700000 lines) gets at least one second per 2000 lines; CHAI_RUN_TIMEOUT, when set, still wins
program_lines="$(wc -l < jprogram.chai)"
if [ -z "${CHAI_RUN_TIMEOUT:-}" ] && [ $((program_lines / 2000)) -gt "$run_seconds" ]; then
    run_seconds=$((program_lines / 2000))
fi
echo "ChaiScript run time limit: $run_seconds seconds ($program_lines lines)"
timeout -k 10 $((run_seconds + 30)) "$host" jprogram.chai "$run_seconds" < /dev/null > "$object_dir/run.raw" 2>&1 || status=$?
tr -d '\r' < "$object_dir/run.raw" > "$object_dir/run.out"
# Every reset static initializer exception line, then the first 200 other lines
grep -E '^ChaiScript static initializer .* left exception ' "$object_dir/run.out"
grep -v -E '^ChaiScript static initializer .* left exception ' "$object_dir/run.out" | head -200
line="$(grep '^ChaiScript error' "$object_dir/run.out" | grep -o -E '[0-9]+, [0-9]+\)' | head -1 | sed -E 's/^([0-9]+),.*/\1/')"
if [ -n "$line" ]; then
    echo "ChaiScript error in: $(head -n "$line" jprogram.chai | grep '^// jfile ' | tail -1 | sed 's|^// jfile ||') (program line $line)"
    sed -n "${line}p" jprogram.chai | cut -c1-300
fi
[ "$status" = "0" ] || problem "run failed: host exit $status"
grep -q '^ChaiScript program initialized$' "$object_dir/run.out" || problem "run printed no \"ChaiScript program initialized\""
# The reports (K) and the last two non-empty lines: exactly the key line of this generation and the count line with
# N = to-run and K = the reports printed (nothing may follow them)
reports="$(grep -c -E '^ChaiScript static initializer [A-Za-z0-9_]+ left exception ' "$object_dir/run.out")"
last_two="$(grep -v -E '^[[:space:]]*$' "$object_dir/run.out" | tail -2)"
expected_two="ChaiScript static initializers key: $run_key
ChaiScript static initializers run: $to_run ($reports left an exception)"
if [ "$last_two" != "$expected_two" ]; then
    problem "the last two run lines are not the key line and \"ChaiScript static initializers run: $to_run ($reports left an exception)\""
fi
if [ "$errors" = "0" ]; then
    echo "ChaiScript run checked: $artifact $to_run ($reports left an exception) key line ok"
    echo "ChaiScript checked: $artifact"
    exit 0
fi
echo "ChaiScript errors: $errors (generator findings $findings, host exit $status)"
echo "ChaiScript build failed: $artifact" >&2
exit 1
