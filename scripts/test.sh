#!/bin/bash
# Uses a macOS GUI session for the WebKit test. No production user data.
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/version.sh
t=$(mktemp -d /tmp/TraceAlong-suite.XXXXXXXX)
trap 'case "$t" in /tmp/TraceAlong-suite.????????) /usr/bin/python3 -B -c "import shutil,sys;shutil.rmtree(sys.argv[1])" "$t";; esac' EXIT
compile() {
    xcrun swiftc -swift-version 5 -warnings-as-errors "${CORE[@]}" "$@"
}
if [[ "${1:-}" != "--bundle-only" ]]; then
    compile tests/StoreTests.swift -o "$t/base"
    "$t/base" | tee "$t/store"
    echo "Store checks: $(grep -c '^PASS:' "$t/store")"
    compile tests/Advanced.swift -o "$t/advanced"
    "$t/advanced"
    compile tests/AgentFlow.swift -o "$t/flow"
    "$t/flow"
    compile tests/Exercise.swift -o "$t/exercise"
    "$t/exercise" examples
    ./tests/BridgeTest.sh
    compile -DTA_FIXTURE mcp/main.swift -o "$t/helper"
fi
compile tests/Fixture.swift -o "$t/fixture"
if [[ "${1:-}" == "--bundle-only" ]]; then
    app="$2"
    codesign --verify --strict --deep --verbose=2 "$app"
    "$app/Contents/MacOS/TraceAlong" --smoke "$(mktemp -d /tmp/TraceAlong-smoke.XXXXXXXX)"
    tool="$app/Contents/Helpers/tracealong-mcp"
    [[ "$("$tool" --version)" == "$VERSION" ]]
    compile tests/Exercise.swift -o "$t/exercise"
    "$t/exercise" "$app/Contents/Resources/examples"
    export TA_USE_BUNDLE=1
else
    unset TA_USE_BUNDLE
    tool="$t/helper"
fi
/usr/bin/python3 -B tests/protocol.py "$tool" "$t/fixture"
compile tests/AgentFixture.swift -o "$t/agent-fixture"
/usr/bin/python3 -B tests/first_run.py "$tool" "$t/agent-fixture"
if [[ -n "${TA_SDK_DIR:-}" ]]; then
    # Optional SDKs are kept outside the source tree and are never distributed.
    sdk=$(cd "$TA_SDK_DIR" && pwd)
    work=$(mktemp -d "$sdk/check.XXXXXXXX")
    cp tests/interop.mjs "$work/check.mjs"
    "$sdk/.venv/bin/python" -B tests/interop.py "$tool" "$t/fixture" "$work/check.mjs" "$t/agent-fixture"
    unlink "$work/check.mjs"
    rmdir "$work"
fi
echo "All requested checks passed."
