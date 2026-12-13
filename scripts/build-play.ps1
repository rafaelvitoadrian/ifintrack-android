param(
    [ValidateSet('basic','notifications')][string]$Flavor = 'basic',
    [Parameter(Mandatory=$true)][uri]$ApiHost,
    [uri]$AgentHost = 'https://akunkeuangan-finance-agent.bloksbgt.workers.dev',
    [ValidateRange(1,2100000000)][int]$BuildNumber = 5000,
    [string]$FlutterSdk = (Join-Path $PSScriptRoot '../.local-sdk/flutter')
)
$ErrorActionPreference = 'Stop'
foreach ($endpoint in @($ApiHost, $AgentHost)) {
    if ($endpoint.Scheme -ne 'https' -or !$endpoint.Host -or $endpoint.UserInfo -or $endpoint.Query -or $endpoint.Fragment -or $endpoint.AbsolutePath -ne '/') {
        throw 'Play endpoints must be HTTPS origins without credentials, query or fragment.'
    }
}
if (!(Test-Path (Join-Path $PSScriptRoot '../flutter_app/android/keystore.properties'))) {
    throw 'Configure the private upload signing key before building a Play bundle.'
}
if ($env:IFINTRACK_QA -eq '1') { throw 'A QA package cannot be prepared for Play.' }
$env:IFINTRACK_ALLOW_CLEARTEXT = '0'
$flutter = (Resolve-Path -LiteralPath (Join-Path $FlutterSdk 'bin/flutter.bat')).Path
Push-Location (Join-Path $PSScriptRoot '../flutter_app')
try {
    & $flutter build appbundle --release --flavor $Flavor "--build-number=$BuildNumber" "--dart-define=API_HOST=$($ApiHost.AbsoluteUri.TrimEnd('/'))" "--dart-define=AGENT_HOST=$($AgentHost.AbsoluteUri.TrimEnd('/'))"
    if ($LASTEXITCODE -ne 0) { throw 'Flutter bundle build failed.' }
} finally { Pop-Location }
