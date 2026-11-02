param(
    [string]$FlutterSdk = (Join-Path $PSScriptRoot '../.local-sdk/flutter'),
    [string]$AndroidSdk = "$env:LOCALAPPDATA/Android/Sdk",
    [string]$Jdk = 'C:/Program Files/Java/jdk-21'
)
$ErrorActionPreference = 'Stop'
$flutterPath = (Resolve-Path -LiteralPath $FlutterSdk).Path
$androidPath = (Resolve-Path -LiteralPath $AndroidSdk).Path
if (!(Test-Path -LiteralPath (Join-Path $flutterPath 'bin/flutter.bat'))) {
    throw 'FlutterSdk must be a Windows Flutter SDK with bin/flutter.bat.'
}
if (!(Test-Path -LiteralPath (Join-Path $androidPath 'platform-tools/adb.exe'))) {
    throw 'AndroidSdk must contain platform-tools/adb.exe.'
}
# Forward slashes avoid Java properties escaping on Windows.
$properties = @(
    '# Local Windows paths; do not commit this file.',
    ('sdk.dir=' + $androidPath.Replace('\','/')),
    ('flutter.sdk=' + $flutterPath.Replace('\','/'))
)
[IO.File]::WriteAllLines((Join-Path $PSScriptRoot '../flutter_app/android/local.properties'), $properties, [Text.UTF8Encoding]::new($false))
$env:ANDROID_HOME = $androidPath
$env:ANDROID_SDK_ROOT = $androidPath
$env:JAVA_HOME = (Resolve-Path -LiteralPath $Jdk).Path
$env:PATH = "$flutterPath/bin;$androidPath/platform-tools;$env:PATH"
Write-Output "Windows SDK configured: $flutterPath"
& (Join-Path $flutterPath 'bin/flutter.bat') config --jdk-dir $env:JAVA_HOME --android-sdk $androidPath
& (Join-Path $flutterPath 'bin/flutter.bat') --version
