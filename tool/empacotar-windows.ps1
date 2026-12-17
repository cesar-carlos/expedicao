# Executar após flutter build windows --release.
param([string]$ISCC = "$env:ProgramFiles\Inno Setup 7\ISCC.exe")
$ErrorActionPreference = 'Stop'
$ISCC = (Resolve-Path -LiteralPath $ISCC).Path

Push-Location (Split-Path $PSScriptRoot)
try {
    $source = (Resolve-Path 'build/windows/x64/runner/Release').Path
    $version = (Select-String -Path pubspec.yaml -Pattern '^version: (\d+\.\d+\.\d+\+\d+)$').Matches.Groups[1].Value
    $exe = Get-Item "$source/app_expedicao.exe"
    if (!$version -or $exe.VersionInfo.ProductVersion -ne $version) {
        throw 'A versão compilada difere do pubspec.yaml.'
    }
    $files = Get-ChildItem -LiteralPath $source -Recurse -Force -File
    if ($files | Where-Object { $_.Name -match '^\.env|^native_assets\.json$|[.](pfx|key|pdb|log|msix|msi|zip)$' }) {
        throw 'Arquivos indevidos na pasta Release. Gere uma compilação limpa.'
    }
    $base = "Expedicao-$($version.Replace('+','-'))-Windows-x64"
    $out = (New-Item -ItemType Directory -Path "build/dist/$base" -Force).FullName
    & $ISCC --quiet --no-ide-signtools "--output-dir=$out" "--output-filename=$base-Setup" tool/setup.iss
    if ($LASTEXITCODE) { throw "Inno Setup falhou ($LASTEXITCODE)" }
    if ((Get-Item "$out/$base-Setup.exe").VersionInfo.ProductVersion.Trim() -ne $version) {
        throw 'Versão incorreta no instalador.'
    }
    Compress-Archive -Path "$source/*" -DestinationPath "$out/$base.zip" -Force
    foreach ($file in "$base.zip","$base-Setup.exe") {
        $hash = (Get-FileHash "$out/$file" -Algorithm SHA256).Hash.ToLowerInvariant()
        Set-Content -Path "$out/$file.sha256" -Value "$hash  $file" -Encoding ascii
        Write-Output "$hash  $file"
    }
} finally {
    Pop-Location
}
