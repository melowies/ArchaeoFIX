param(
    [string]$DeviceId = ""
)

$shortPath = (cmd /c "for %I in (""$PSScriptRoot"") do @echo %~sI").Trim()

if ([string]::IsNullOrWhiteSpace($shortPath)) {
    throw "Could not resolve the short ASCII path for this project."
}

Push-Location $shortPath

try {
    if ([string]::IsNullOrWhiteSpace($DeviceId)) {
        flutter run
    }
    else {
        flutter run -d $DeviceId
    }
}
finally {
    Pop-Location
}
