#!/usr/bin/env bash
# Shared test helper for BATS tests.
# Loaded via `load test_helper` at the top of each .bats file.

# Absolute path to the project root
PROJECT_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"

# Run from a git hook (the pre-commit suite), git exports GIT_INDEX_FILE, and
# in a linked worktree GIT_DIR too. Left set, they point every throwaway repo a
# test creates at the repository being committed to, which fails tests in a
# plain checkout and rewrites the real repo's config and branches in a
# worktree. Drop every repo-local variable git would honor.
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)

# Load BATS helper libraries
load "$PROJECT_ROOT/test/bats/bats-support/load"
load "$PROJECT_ROOT/test/bats/bats-assert/load"

# ---- per-test setup/teardown ---------------------------------------------

setup() {
    # Never inherit one: teardown deletes whatever this names.
    unset TEST_TMPDIR

    # CI splits a slow file across jobs: BATS_SHARD=i/n runs only the tests
    # whose number, counted from 0, is i modulo n, and skips the rest.
    if [[ -n "${BATS_SHARD:-}" ]] \
        && (( (BATS_TEST_NUMBER - 1) % ${BATS_SHARD#*/} != ${BATS_SHARD%/*} )); then
        skip "in another shard"
    fi

    TEST_TMPDIR="$(mktemp -d)"
    export TEST_TMPDIR

    # Override HOME so config file tests are isolated
    export REAL_HOME="$HOME"
    export HOME="$TEST_TMPDIR/home"
    mkdir -p "$HOME"
    # Overrides the HOME-based default, so tests would install outside it.
    unset MCP_HOME
}

teardown() {
    # Unset when setup skipped the test for another shard.
    [[ -z "${TEST_TMPDIR:-}" ]] || rm -rf "$TEST_TMPDIR"
}

# ---- helpers -------------------------------------------------------------

# Source the shared library in a clean state (reset double-source guard).
source_lib() {
    unset _LIB_REVIEW_LOOP_LOADED
    # shellcheck source=lib/lib-review-loop
    source "$PROJECT_ROOT/lib/lib-review-loop"
}
