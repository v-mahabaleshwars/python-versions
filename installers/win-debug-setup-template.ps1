$ErrorActionPreference = "Stop"
$Version = "{{__VERSION__}}"
$Architecture = "x64-debug"
$ToolcacheRoot = $env:AGENT_TOOLSDIRECTORY
if ([string]::IsNullOrWhiteSpace($ToolcacheRoot)) {
    $ToolcacheRoot = $env:RUNNER_TOOL_CACHE
}
if ([string]::IsNullOrWhiteSpace($ToolcacheRoot)) {
    throw "Set AGENT_TOOLSDIRECTORY or RUNNER_TOOL_CACHE before installing debug Python."
}

$PythonVersionPath = Join-Path $ToolcacheRoot "Python/$Version"
$PythonArchPath = Join-Path $PythonVersionPath $Architecture
$Complete = Join-Path $PythonVersionPath "$Architecture.complete"
$Payload = Join-Path $PSScriptRoot "python"
$AbiVersion = ($Version.Split('.') | Select-Object -First 2) -join ''
$RequiredFiles = @(
    "python.exe", "python${AbiVersion}_d.dll", "include/Python.h", "include/pyconfig.h",
    "libs/python${AbiVersion}_d.lib", "Lib/encodings/__init__.py", "Lib/ensurepip/__init__.py"
)

foreach ($file in $RequiredFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $Payload $file) -PathType Leaf)) {
        throw "The CPython $Version $Architecture package is missing '$file'."
    }
}

if (Test-Path -LiteralPath $Complete) {
    Remove-Item -LiteralPath $Complete -Force
}
if (Test-Path -LiteralPath $PythonArchPath) {
    Remove-Item -LiteralPath $PythonArchPath -Recurse -Force
}
New-Item -ItemType Directory -Path $PythonArchPath -Force | Out-Null
Get-ChildItem -LiteralPath $Payload -Force | Copy-Item -Destination $PythonArchPath -Recurse -Force

$Python = Join-Path $PythonArchPath "python.exe"
$ValidateInterpreter = @'
import sys, sysconfig
from pathlib import Path

if sys.version.split()[0] != sys.argv[1] or not hasattr(sys, "gettotalrefcount"):
    raise SystemExit("Expected the matching CPython debug interpreter.")
if sysconfig.get_platform() != "win-amd64" or sysconfig.get_config_var("Py_GIL_DISABLED"):
    raise SystemExit("Expected Windows x64 CPython with the GIL enabled.")

import _ssl, _sqlite3

root = Path(sys.argv[2]).resolve()
if Path(sys.base_prefix).resolve() != root or any(
    not Path(module.__file__).resolve().is_relative_to(root)
    for module in (sysconfig, _ssl, _sqlite3)
):
    raise SystemExit("Debug Python did not load its own standard library.")
'@
$ValidateInterpreter | & $Python -I -B - $Version $PythonArchPath
if ($LASTEXITCODE -ne 0) {
    throw "CPython $Version $Architecture validation failed (exit code $LASTEXITCODE). Ensure the x64 MSVC and Windows SDK debug runtimes are installed."
}

& $Python -I -m ensurepip --default-pip
if ($LASTEXITCODE -ne 0) {
    throw "Failed to bootstrap pip for CPython $Version $Architecture (exit code $LASTEXITCODE)."
}
New-Item -ItemType File -Path $Complete | Out-Null
