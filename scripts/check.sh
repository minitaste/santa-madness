#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

export PATH="$HOME/.rokit/bin:$PATH"

echo "=== [1/5] Architecture & Network Parity Lint ==="
lune run scripts/lint_architecture.luau

echo "=== [2/5] Strict Luau Static Type Analysis (luau-lsp) ==="
if [ ! -f globalTypes.d.luau ]; then
	echo "Fetching Roblox globalTypes.d.luau..."
	curl -sSfL "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.42.0/scripts/globalTypes.d.luau" -o globalTypes.d.luau
fi
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --sourcemap=sourcemap.json --definitions=globalTypes.d.luau --base-luaurc=.luaurc src

if [ -d tests/Specs ]; then
	rojo sourcemap test.project.json -o sourcemap-test.json
	luau-lsp analyze --sourcemap=sourcemap-test.json --definitions=globalTypes.d.luau --base-luaurc=.luaurc tests/Framework tests/Helpers tests/Specs tests/StudioTestRunner.server.luau
fi

echo "=== [3/5] Selene Linter ==="
if [ ! -f roblox.yml ]; then
	selene generate-roblox-std >/dev/null
fi
if [ -d tests ]; then
	selene src tests
else
	selene src
fi

echo "=== [4/5] Headless Lune Test Suite ==="
lune run scripts/run_tests.luau

echo "=== [5/5] Production & Studio-Test Rojo Builds ==="
rojo build default.project.json -o "santa-madness.rbxlx"
rojo build test.project.json -o "santa-madness-test.rbxlx"

echo ""
echo "✅ ALL VERIFICATION GATES PASSED!"
