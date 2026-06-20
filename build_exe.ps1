# Exports the project to a single Windows EXE (PCK embedded) for revision testing.
#
#   exit 0 -> export succeeded; build\godot-ide.exe is ready to run
#   exit 1 -> export failed (missing templates, parse error, etc.)
#
# Usage:
#   build_exe.ps1            # release build -> build\godot-ide.exe
#   build_exe.ps1 -Debug     # debug build (keeps console/stderr output)
#
# One-time prerequisite: install the 4.6.1.stable export templates via
# Godot -> Editor -> Manage Export Templates -> Download and Install.

param(
	[switch]$Debug
)

$ErrorActionPreference = "Stop"

$godot = if ($env:GODOT_BIN) { $env:GODOT_BIN } else {
	"C:\Users\User\Documents\Godot\exe\Godot_v4.6.1-stable_win64.exe"
}
if (-not (Test-Path $godot)) {
	Write-Error "Godot binary not found: $godot  (set `$env:GODOT_BIN to override)"
	exit 1
}

$projectRoot = $PSScriptRoot
$preset = "Windows Desktop"
$out = Join-Path $projectRoot "build\godot-ide.exe"

New-Item -ItemType Directory -Force -Path (Join-Path $projectRoot "build") | Out-Null

$mode = if ($Debug) { "--export-debug" } else { "--export-release" }
& $godot --headless --path $projectRoot $mode $preset $out
$code = $LASTEXITCODE

if ($code -eq 0 -and (Test-Path $out)) {
	$sizeMB = [math]::Round((Get-Item $out).Length / 1MB, 1)
	Write-Host "Export OK -> $out ($sizeMB MB)"
} else {
	Write-Host "Export FAILED (exit $code) -- see errors above."
}
exit $code
