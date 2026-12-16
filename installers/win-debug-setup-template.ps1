$ErrorActionPreference = "Stop"
$Version = "{{__VERSION__}}"
$NativeVersion = "{{__NATIVE_VERSION__}}"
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
    "python.exe", "python_d.exe", "python${AbiVersion}_d.dll", "include/Python.h", "include/pyconfig.h",
    "libs/python${AbiVersion}_d.lib", "Lib/encodings/__init__.py", "Lib/ensurepip/__init__.py",
    "DLLs/_tkinter_d.pyd", "DLLs/_ctypes_d.pyd", "DLLs/_ssl_d.pyd", "DLLs/_sqlite3_d.pyd"
)
if ([version]($Version.Split('-')[0]) -ge [version]"3.16") {
    $RequiredFiles += @(
        "Lib/venv/scripts/nt/venvlauncher.exe", "Lib/venv/scripts/nt/venvwlauncher.exe",
        "Lib/test/support/__init__.py", "Lib/test/libregrtest/__init__.py"
    )
}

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

import _ctypes, _ssl, _sqlite3, _tkinter

root = Path(sys.argv[2]).resolve()
if Path(sys.base_prefix).resolve() != root or any(
    root not in Path(module.__file__).resolve().parents
    for module in (sysconfig, _ctypes, _ssl, _sqlite3, _tkinter)
):
    raise SystemExit("Debug Python did not load its own standard library.")
'@
$ValidateInterpreter | & $Python -I -B - $NativeVersion $PythonArchPath
if ($LASTEXITCODE -ne 0) {
    throw "CPython $Version $Architecture validation failed (exit code $LASTEXITCODE). Ensure the x64 MSVC and Windows SDK debug runtimes are installed."
}

& $Python -I -m ensurepip --default-pip
if ($LASTEXITCODE -ne 0) {
    throw "Failed to bootstrap pip for CPython $Version $Architecture (exit code $LASTEXITCODE)."
}
New-Item -ItemType File -Path $Complete | Out-Null
