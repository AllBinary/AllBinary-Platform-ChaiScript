#!/usr/bin/env bash

# Checks the ChaiScript files the ChaiScript converter generated. The ChaiScript files are the Goose converter's output
# translated to ChaiScript 6.1, so a project is one program like Goose, Io and Berry: the hand written runtime, the
# ChaiScript sources of the dependencies (META-INF/chaiscript/src of their jars) and this project are copied to one tree and
# ChaiScriptProgramGenerator writes jprogram.chai (class ids, class tables, every file, method dispatchers, field accessors,
# and stubs for classes of dependencies Maven does not add, which are reported). ChaiScript resolves names only when a line
# runs, so the generator checks the program statically (missing classes, unresolved members, undefined functions, argument
# counts, undeclared names, literal keys, int literals without ll and syntax the translator never writes), then the C++
# host allbinary_chai_check (a chaiscript::ChaiScript engine with the runtime's jx_ natives) parses the whole program (a
# syntax error stops it before anything runs; the error line is mapped back to its file) and runs it: the runtime setup,
# the String literals and every static initializer, then "ChaiScript program initialized". A ChaiScript error (an unknown
# function, a wrong argument count or type ...) or the time limit fails the module. An exception a static initializer
# leaves is reported ("ChaiScript static initializer X__clinit left exception ...", every such line is printed) and reset,
# not fatal (Tier 3, as Hare and GNU Awk); the run must end with "ChaiScript static initializers run: N (K left an
# exception)", else the module fails.
# This project's sources are written to <output>/src.
# Arguments: source_dir output_dir object_dir dependency_dir runtime_dir compiler "flags" artifactId fail_on_error
# compiler: the host's C++ source allbinary_chai_check.cpp (build_host.sh next to it builds the host once into a cache
# keyed by the source) or a built allbinary_chai_check.exe; the environment variable CHAI_HOST, when set, names the host
# exe instead; flags: the run's timeout in seconds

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
fail_on_error="${9:-true}"
run_seconds="${compiler_flags[0]:-120}"
generator="G:/mnt/bc/mydev/work/allbinary_src/JavaAsXmlToLanguageLibraryM/src/main/java/org/allbinary/converter/chaiscript/ChaiScriptProgramGenerator.java"

if [ ! -d "$source_dir" ]; then
    echo "No ChaiScript sources: $source_dir"
    exit 0
fi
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
    echo "ChaiScript host not found: ${host:-$compiler}"
    echo "ChaiScript build failed: $artifact" >&2
    exit 1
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
# A file more dependency modules have: the one of a module that is not a No*/Null*/None* stub, else the one with more
# functions (a superset satisfies code written against the smaller one), as for Goose
if [ -d "$dependency_dir/modules" ]; then
    perl -e '
        use strict;
        my ($modules, $target) = @ARGV;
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
            my $best = $list[0];
            for my $module (@list[1..$#list]) {
                my ($a, $b) = (stub($best), stub($module));
                if ($a != $b) {
                    $best = $module if $a;
                } elsif (members("$modules/$module/$relative") > members("$modules/$best/$relative")) {
                    $best = $module;
                }
            }
            print "ChaiScript duplicate file $relative: using $best (of @list)\n";
            system("cp", "$modules/$best/$relative", "$target/$relative");
        }
    ' "$dependency_dir/modules" "$tree"
fi
cp -R "$source_dir/." "$tree/"
echo "ChaiScript files: $(find "$source_dir" -type f -name '*.chai' | wc -l)"

# A deep project folder plus a deep package can pass the Windows 260 character path limit, so the program is made in a
# short temporary copy of the tree
short_tree="$(mktemp -d /tmp/chaiXXXXXX)"
trap 'rm -rf "$short_tree"' EXIT
cp -R "$tree/." "$short_tree/"
cd "$short_tree" || exit 1
generated="$(java "$generator" . jprogram.chai)" || { echo "$generated"; exit 1; }
echo "$generated"
# The classes the program has, so an optional dependency adder adds only classes no file defines
grep -h -o -E "^// j(class|interface) [A-Za-z0-9_]+" -r --include='*.chai' . | sed 's/^.* //' | sort -u > "$object_dir/defined.txt"
cp jprogram.chai "$object_dir/"

errors=0
# A class no file of the program defines, a member or virtual method no class of the program has, a function no file
# defines or called with another argument count, an undeclared name, a missing literal, a duplicate function, an int
# literal or syntax the translator never writes: the module fails
findings="$(echo "$generated" | grep -c -E '^ChaiScript (missing class|unresolved|undefined function|arity|undeclared|missing literal|syntax|duplicate function|int literal|findings not shown):')"
errors=$((errors + findings))
# The host parses all of the program (nothing runs on a syntax error, exit 3) and runs it: the runtime setup, the String
# literals and every static initializer (a ChaiScript error exits 1, the time limit 2)
output="$(timeout $((run_seconds + 30)) "$host" jprogram.chai "$run_seconds" < /dev/null 2>&1)"
status=$?
# Every reset static initializer exception line, then the first 60 other lines
echo "$output" | grep "^ChaiScript static initializer .* left exception "
echo "$output" | grep -v "^ChaiScript static initializer .* left exception " | head -60
line="$(echo "$output" | grep '^ChaiScript error' | grep -o -E '[0-9]+, [0-9]+\)' | head -1 | sed -E 's/^([0-9]+),.*/\1/')"
if [ -n "$line" ]; then
    echo "ChaiScript error in: $(head -n "$line" jprogram.chai | grep '^// jfile ' | tail -1 | sed 's|^// jfile ||') (program line $line)"
    sed -n "${line}p" jprogram.chai | cut -c1-300
fi
if [ "$status" != "0" ] || ! echo "$output" | grep -q "^ChaiScript static initializers run: " || ! echo "$output" | grep -q "^ChaiScript program initialized"; then
    errors=$((errors + 1))
fi
if [ "$errors" = "0" ]; then
    echo "ChaiScript checked: $artifact"
    exit 0
fi
echo "ChaiScript errors: $errors (generator findings $findings, host exit $status)"
echo "ChaiScript build failed: $artifact" >&2
if [ "$fail_on_error" = "true" ]; then
    exit 1
fi
exit 0
