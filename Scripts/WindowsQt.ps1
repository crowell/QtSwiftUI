# Dot-source this script before running SwiftPM with a Qt 6 MSVC kit.
param([string]$QtRoot = $env:QT_ROOT_DIR)
$ErrorActionPreference = 'Stop'
if (!$QtRoot -or !(Test-Path "$QtRoot\lib\Qt6Widgets.lib")) {
    throw 'Pass the path to a Qt 6 MSVC kit, or set QT_ROOT_DIR.'
}
# Clang stops discovering the MSVC libraries once LIB is set. Initialize
# the x64 developer shell before appending the Qt directories.
if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'Install the Visual Studio C++ desktop build tools.' }
    & "$vs\Common7\Tools\Launch-VsDevShell.ps1" -Arch amd64 -HostArch amd64 -SkipAutomaticLocation
}
$env:QT_ROOT_DIR = $QtRoot
$env:Path = "$QtRoot\bin;$env:Path"
$env:QT_PLUGIN_PATH = "$QtRoot\plugins"
# The offscreen platform plugin uses FreeType instead of the Windows
# system font database. Respect an explicit font fixture directory.
if (!$env:QT_QPA_FONTDIR) { $env:QT_QPA_FONTDIR = "$env:WINDIR\Fonts" }
$env:LIB = "$QtRoot\lib;$env:LIB"
$env:INCLUDE = "$QtRoot\include;$QtRoot\include\QtCore;$QtRoot\include\QtGui;$QtRoot\include\QtWidgets;$env:INCLUDE"
