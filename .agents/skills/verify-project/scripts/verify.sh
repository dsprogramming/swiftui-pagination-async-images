#!/bin/bash

set -u
set -o pipefail

repository_root="$(git rev-parse --show-toplevel)" || exit 1
cd "$repository_root" || exit 1

verification_log_directory="$(mktemp -d "${TMPDIR:-/tmp}/pagination-verification.XXXXXX")" || exit 1
verification_device="${VERIFY_DEVICE:-iPhone Air}"
overall_status=0

run_and_capture() {
    local label="$1"
    local log_name="$2"
    shift 2

    echo
    echo "=== $label ==="
    echo "+ $*"
    "$@" 2>&1 | tee "$verification_log_directory/$log_name"
    local pipeline_status=("${PIPESTATUS[@]}")
    if [[ "${pipeline_status[0]}" -ne 0 || "${pipeline_status[1]}" -ne 0 ]]; then
        echo "FAILED: $label (command=${pipeline_status[0]}, tee=${pipeline_status[1]})"
        overall_status=1
    else
        echo "PASSED: $label"
    fi
}

run_and_capture \
    "Git status" \
    "01-git-status.log" \
    git status --short --untracked-files=all

run_and_capture \
    "Git whitespace validation" \
    "02-git-diff-check.log" \
    git diff --check

run_and_capture \
    "Codex repository-policy tests" \
    "03-codex-policy-tests.log" \
    /usr/bin/python3 -B -m unittest discover -s .codex/tests -p 'test_*.py'

run_and_capture \
    "Xcode repository-policy tests" \
    "04-xcode-policy-tests.log" \
    xcodebuild -project PaginationAndAsyncImages.xcodeproj -scheme PaginationAndAsyncImages \
    -destination "platform=iOS Simulator,name=$verification_device" \
    -only-testing:PaginationAndAsyncImagesTests/RepositoryPolicyTests test

if [[ "$overall_status" -ne 0 ]]; then
    echo
    echo "Verification logs: $verification_log_directory"
    echo "VERIFICATION FAILED BEFORE CANONICAL BUILD"
    echo "Repository policy checks must pass before the complete suite can run offline."
    exit 1
fi

run_and_capture \
    "Canonical build" \
    "05-canonical-build.log" \
    xcodebuild -project PaginationAndAsyncImages.xcodeproj -scheme PaginationAndAsyncImages \
    -destination 'generic/platform=iOS Simulator' build

run_and_capture \
    "Complete canonical unit and UI test suite" \
    "06-canonical-tests.log" \
    xcodebuild -project PaginationAndAsyncImages.xcodeproj -scheme PaginationAndAsyncImages \
    -destination "platform=iOS Simulator,name=$verification_device" test

warning_candidates="$verification_log_directory/warning-candidates.log"
accepted_warnings="$verification_log_directory/accepted-external-warnings.log"
unexpected_warnings="$verification_log_directory/unexpected-project-warnings.log"
: > "$warning_candidates"
: > "$accepted_warnings"
: > "$unexpected_warnings"

grep -Eih \
    'warning:|Metadata extraction skipped|DebuggerVersionStore|no debugger version|does not contain a debugger version|UIAccessibilityLoaderWebShared' \
    "$verification_log_directory"/04-xcode-policy-tests.log \
    "$verification_log_directory"/05-canonical-build.log \
    "$verification_log_directory"/06-canonical-tests.log \
    > "$warning_candidates" || true

/usr/bin/python3 -B \
    .agents/skills/verify-project/scripts/classify_warnings.py \
    "$warning_candidates" \
    "$accepted_warnings" \
    "$unexpected_warnings" || overall_status=1

echo
echo "=== Warning classification ==="
if [[ -s "$accepted_warnings" ]]; then
    echo "Accepted external Xcode/runtime diagnostics:"
    cat "$accepted_warnings"
else
    echo "Accepted external Xcode/runtime diagnostics: none emitted"
fi

if [[ -s "$unexpected_warnings" ]]; then
    echo "Unexpected app-source, compiler, concurrency, or undocumented warnings:"
    cat "$unexpected_warnings"
    overall_status=1
else
    echo "Unexpected app-source, compiler, concurrency, or undocumented warnings: none"
fi

echo
echo "Verification logs: $verification_log_directory"
if [[ "$overall_status" -ne 0 ]]; then
    echo "VERIFICATION FAILED"
    exit 1
fi

echo "VERIFICATION PASSED"
