# Runs the in-repo test suite headlessly and returns its exit code.
#
#   exit 0 -> all tests passed
#   exit 1 -> one or more failures (or no tests found)
#
# Usage:
#   tests\run_tests.ps1                 # run every res://tests/**/*_test.gd suite
#   tests\run_tests.ps1 gd_linter       # run only suites whose path contains "gd_linter"
#
# Runs tests/test_main.tscn as a SCENE (not `-s`) so the project's autoloads (Settings)
# are live during tests. The runner script quits with the exit code itself.

param(
	[string]$Filter = ""
)

$ErrorActionPreference = "Stop"

$godot = if ($env:GODOT_BIN) { $env:GODOT_BIN } else {
	"C:\Users\User\Documents\Godot\exe\Godot_v4.6.1-stable_win64.exe"
}
if (-not (Test-Path $godot)) {
	Write-Error "Godot binary not found: $godot  (set `$env:GODOT_BIN to override)"
	exit 1
}

$projectRoot = Split-Path -Parent $PSScriptRoot
$scene = "res://tests/test_main.tscn"

# Everything after `--` is forwarded to the runner via OS.get_cmdline_user_args().
if ($Filter) {
	& $godot --headless --path $projectRoot $scene -- $Filter
} else {
	& $godot --headless --path $projectRoot $scene
}
exit $LASTEXITCODE
