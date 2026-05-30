param(
    [string]$DeviceId = "",
    [string]$ApiBaseUrl = ""
)

$shortPath = (cmd /c "for %I in (""$PSScriptRoot"") do @echo %~sI").Trim()

if ([string]::IsNullOrWhiteSpace($shortPath)) {
    throw "Could not resolve the short ASCII path for this project."
}

Push-Location $shortPath

try {
    $flutterArgs = @("run")

    if ([string]::IsNullOrWhiteSpace($DeviceId)) {
        if (-not [string]::IsNullOrWhiteSpace($ApiBaseUrl)) {
            $flutterArgs += "--dart-define=API_BASE_URL=$ApiBaseUrl"
        }
    }
    else {
        $flutterArgs += @("-d", $DeviceId)
        if (-not [string]::IsNullOrWhiteSpace($ApiBaseUrl)) {
            $flutterArgs += "--dart-define=API_BASE_URL=$ApiBaseUrl"
        }
    }

    flutter @flutterArgs
}
finally {
    Pop-Location
}
