#!/bin/sh
# Runs the tests: all of them, or those whose name contains the first argument.
# Everything they write is in one new temporary folder, removed at the end.
set -u
umask 077
# What the hooks use, and not what else is installed.
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
tests=$(cd "$(dirname "$0")" && pwd) || exit 1
# shellcheck disable=SC2034 # for the tests
repo=$(dirname "$tests")
filter=${1:-}

root=$(mktemp -d "${TMPDIR:-/tmp}/hook-tests.XXXXXXXX") || exit 1
trap 'chmod -R u+rwx "$root"; rm -rf "$root"' EXIT
trap 'exit 1' HUP INT TERM

# shellcheck source=tests/lib.sh
. "$tests/lib.sh"

# The tests of a file: every function whose name begins with "test".
names_in() { sed -n 's/^[[:space:]]*\(test[^[:space:](]*\)[[:space:]]*().*/\1/p' "$1"; }

# A test that would not run, or a second one of the same name, must not go unnoticed.
all=
for file in "$tests"/*.sh; do
    case ${file##*/} in
    run.sh | lib.sh) continue ;;
    test_*.sh) ;;
    *) die "${file##*/}: the name of a file with tests begins with test_" ;;
    esac
    [ -n "$(names_in "$file")" ] || die "${file##*/} has no tests"
    for name in $(names_in "$file"); do
        case $name in test_*[![:lower:][:digit:]_]* | test_ | test[!_]*) die "$name: a test is called test_ and small letters" ;; esac
        case " $all " in *" $name "*) die "$name: this name is there twice" ;; esac
        all="$all $name"
    done
done

passed=0
failed=0
for file in "$tests"/test_*.sh; do
    # shellcheck source=/dev/null
    . "$file"
    # shellcheck disable=SC2013 # a name has no spaces
    for name in $(names_in "$file"); do
        case $name in *"$filter"*) ;; *) continue ;; esac
        # A shell of its own: a failed check ends it, and nothing stays behind.
        # Not in the condition of an if, where the shell ignores set -e.
        (
            set -e
            box=$root/$name
            new_box
            "$name"
        ) >"$root/log" 2>&1
        result=$?
        if [ "$result" -eq 0 ]; then
            passed=$((passed + 1))
            printf 'ok    %s\n' "$name"
        else
            failed=$((failed + 1))
            printf 'FAIL  %s\n' "$name"
            sed 's/^/      /' "$root/log"
        fi
    done
done
printf '%s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ] && [ "$passed" -gt 0 ]
