# Dot-source this script before running SwiftPM with a Qt 6 MSVC kit.
param([string]$QtRoot = $env:QT_ROOT_DIR)
$ErrorActionPreference = 'Stop'
if (!$QtRoot -or !(Test-Path "$QtRoot\lib\Qt6Widgets.lib")) {
    throw 'Pass the path to a Qt 6 MSVC kit, or set QT_ROOT_DIR.'
}
$env:Path = "$QtRoot\bin;$env:Path"
$env:QT_PLUGIN_PATH = "$QtRoot\plugins"
$env:LIB = "$QtRoot\lib;$env:LIB"
$env:CPLUS_INCLUDE_PATH = "$QtRoot\include;$QtRoot\include\QtCore;$QtRoot\include\QtGui;$QtRoot\include\QtWidgets"
