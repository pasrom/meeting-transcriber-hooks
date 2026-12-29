# shellcheck shell=sh
# shellcheck disable=SC2154,SC2016 # set by run.sh and lib.sh; the text is a test of its own

# runner FILE TEXT: runs a copy of the runner with one file of tests.
runner() {
    copy=$box/copy/tests
    mkdir -p "$copy"
    cp -R "$tests/run.sh" "$tests/lib.sh" "$tests/samples" "$copy/"
    find "$copy" -name '*test*.sh' -delete
    printf '%b' "$2" >"$copy/$1"
    code=0
    PATH="$box/tools:$PATH" TMPDIR="$box/tmp" "$copy/run.sh" >"$box/log" 2>&1 || code=$?
    cat "$box/log"
}

refuses() {
    runner "$1" "$2"
    [ "$code" -ne 0 ] || die "the runner reported success"
    grep -qF -- "$3" "$box/log" || die "the runner does not say: $3"
}

test_runner_refuses_a_test_it_would_not_run() {
    good='test_a() { :; }\n'
    refuses test_x.sh "$good"'test_Upper() { :; }\n' test_Upper
    refuses test_x.sh "$good"'test_with-dash() { :; }\n' test_with-dash
    refuses test_x.sh "$good"'testNoLine() { :; }\n' testNoLine
    refuses test_x.sh "$good$good" 'there twice'
    refuses test_x.sh ':\n' 'has no tests'
    refuses x_test.sh "$good" 'begins with test_'
}

# Another iconv or sed in front of the one of macOS can hide a fault of a hook.
test_runner_uses_the_tools_of_the_system() {
    mkdir "$box/tools"
    printf '#!/bin/sh\n' >"$box/tools/iconv"
    chmod 700 "$box/tools/iconv"
    runner test_x.sh 'test_a() {\n [ "$(command -v iconv)" = /usr/bin/iconv ]\n}\n'
    [ "$code" -eq 0 ] || die "another iconv was found"
}

test_runner_runs_a_test_written_with_other_spaces() {
    runner test_x.sh 'test_a() { :; }\n  test_b () { :; }\n'
    [ "$code" -eq 0 ] || die "failed"
    grep -qx '2 passed, 0 failed' "$box/log" || die "not both"
}

test_runner_fails_when_a_check_fails() {
    runner test_x.sh 'test_a() {\n false\n :\n}\n'
    [ "$code" -ne 0 ] || die "the runner reported success"
}
