$ErrorActionPreference = 'Stop'
$tempDirectory = $null
$exitCode = 0

try {
    $projectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).ProviderPath
    $installers = @(Get-ChildItem -LiteralPath $projectRoot -Filter '7z*-x64.exe' -File)
    if ($installers.Count -eq 0) {
        throw "No installer matching 7z*-x64.exe found in $projectRoot."
    }
    if ($installers.Count -gt 1) {
        throw ("Multiple installers found: " + ($installers.Name -join ', '))
    }
    $SourceInstaller = $installers[0].FullName
    $OutputInstaller = Join-Path $projectRoot ($installers[0].BaseName + '-new.exe')
    $BuildRoot = Join-Path $projectRoot 'CPP/7zip'

    $artifacts = [ordered]@{
        '7z.exe' = 'UI/Console/x64/7z.exe'
        '7z.dll' = 'Bundles/Format7zF/x64/7z.dll'
        '7zG.exe' = 'UI/GUI/x64/7zG.exe'
        '7zFM.exe' = 'UI/FileManager/x64/7zFM.exe'
        '7-zip.dll' = 'UI/Explorer/x64/7-zip.dll'
        '7z.sfx' = 'Bundles/SFXWin/x64/7z.sfx'
        '7zCon.sfx' = 'Bundles/SFXCon/x64/7zCon.sfx'
        '7za.exe' = 'Bundles/Alone/x64/7za.exe'
        '7zz.exe' = 'Bundles/Alone2/x64/7zz.exe'
    }
    $replacementScript = Join-Path $PSScriptRoot 'replace-7zip-dll.bat'
    $requiredFiles = @($SourceInstaller, $replacementScript) + @(
        $artifacts.Values | ForEach-Object { Join-Path $BuildRoot $_ }
    )
    $missingFiles = @($requiredFiles | Where-Object {
        -not (Test-Path -LiteralPath $_ -PathType Leaf)
    })
    if ($missingFiles.Count -gt 0) {
        throw ("Required files are missing. Compile first:`n" + ($missingFiles -join "`n"))
    }

    $outputDirectory = (Resolve-Path -LiteralPath (Split-Path -Parent $OutputInstaller)).ProviderPath
    $workDirectory = Join-Path $outputDirectory ('.7zip-package-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $workDirectory | Out-Null
    $tempDirectory = (Resolve-Path -LiteralPath $workDirectory).ProviderPath
    $payloadDirectory = Join-Path $tempDirectory 'payload'
    New-Item -ItemType Directory -Path $payloadDirectory | Out-Null
    foreach ($name in $artifacts.Keys) {
        Copy-Item -LiteralPath (Join-Path $BuildRoot $artifacts[$name]) -Destination (Join-Path $payloadDirectory $name)
    }
    Copy-Item -LiteralPath $replacementScript -Destination (Join-Path $payloadDirectory 'replace-7zip-dll.bat')
    $candidate = Join-Path $tempDirectory 'installer.exe'
    Copy-Item -LiteralPath $SourceInstaller -Destination $candidate
    $sevenZip = Join-Path $BuildRoot $artifacts['7za.exe']
    $names = @($artifacts.Keys) + @('replace-7zip-dll.bat')

    Push-Location -LiteralPath $payloadDirectory
    try {
        # 'a' replaces even older files. The installer supports neither LZMA2 nor BCJ.
        & $sevenZip a -t7z -m0=LZMA:d=5m -mf=off $candidate @names
        if ($LASTEXITCODE -ne 0) {
            throw "Archive update failed (7za exit code $LASTEXITCODE)."
        }
        & $sevenZip t -t7z $candidate
        if ($LASTEXITCODE -ne 0) {
            throw "Archive verification failed (7za exit code $LASTEXITCODE)."
        }
    }
    finally {
        Pop-Location
    }

    # The candidate shares the output volume, so replacement preserves old output on failure.
    if (Test-Path -LiteralPath $OutputInstaller -PathType Leaf) {
        [IO.File]::Replace($candidate, $OutputInstaller, [NullString]::Value)
    }
    else {
        [IO.File]::Move($candidate, $OutputInstaller)
    }
    Write-Host "Installer created: $OutputInstaller"
}
catch {
    Write-Error $_ -ErrorAction Continue
    $exitCode = 1
}
finally {
    if ($tempDirectory) {
        try {
            $cleanupPath = (Resolve-Path -LiteralPath $tempDirectory).ProviderPath
            if ((Split-Path -Parent $cleanupPath) -ne $outputDirectory -or
                (Split-Path -Leaf $cleanupPath) -notmatch '^\.7zip-package-[0-9a-f]{32}$') {
                throw "Unexpected temporary directory: $cleanupPath"
            }
            Remove-Item -LiteralPath $cleanupPath -Recurse -Force
        }
        catch {
            Write-Error $_ -ErrorAction Continue
            $exitCode = 1
        }
    }
}

exit $exitCode
