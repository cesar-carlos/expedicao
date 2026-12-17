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
    $entries = Get-ChildItem -LiteralPath $source -Recurse -Force
    if ($entries | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }) {
        throw 'Remova links e junções da pasta Release antes de empacotar.'
    }
    $files = $entries | Where-Object { !$_.PSIsContainer } | Sort-Object FullName
    if ($files | Where-Object { $_.Name -match '^\.env|^native_assets\.json$|[.](pfx|key|pdb|log|msix|msi|zip)$' }) {
        throw 'Arquivos indevidos na pasta Release. Gere uma compilação limpa.'
    }
    # Recusar sobras de builds anteriores e WAVs diferentes da cópia versionada.
    $sounds = @('Alert','BarcodeScan','Disconected','Error','Fail','Notification') |
        ForEach-Object { "som\$_.wav" }
    $soundFiles = @($entries | Where-Object { $_.FullName.StartsWith("$source\som\", [StringComparison]::OrdinalIgnoreCase) })
    if ($soundFiles.Count -ne $sounds.Count) { throw 'Conteúdo inesperado na pasta som.' }
    # A mesma lista alimenta a cópia e as conferências do instalador e do desinstalador.
    $history = Get-Content -LiteralPath 'tool/hashes-anteriores.json' -Raw | ConvertFrom-Json
    $checks = foreach ($file in $files) {
        $relative = $file.FullName.Substring($source.Length + 1)
        if ($relative -notmatch '^[a-zA-Z0-9._\\ -]+$') { throw "Caminho inválido no pacote: $relative" }
        $hash = (Get-FileHash -LiteralPath $file.FullName).Hash.ToLowerInvariant()
        if ($relative -like 'som\*' -and ($relative -cnotin $sounds -or
            $hash -ne (Get-FileHash -LiteralPath "windows\$relative").Hash)) {
            throw "Som ausente ou divergente na compilação: $relative"
        }
        $previous = $history.$relative -join ';'
        if ($previous -and $previous -cnotmatch '^[0-9a-f]{64}(;[0-9a-f]{64})*$') {
            throw "Histórico inválido para $relative"
        }
        [pscustomobject]@{ Path = $relative; Hash = $hash; Previous = $previous }
    }
    foreach ($required in @('data\app.so') + $sounds) {
        if ($required -cnotin $checks.Path) { throw "Pacote incompleto. Falta $required." }
    }
    $checks | ForEach-Object {
        $dir = Split-Path $_.Path
        if ($dir) { $dir = "\$dir" }
        $entry = 'Source: "{{#ReleaseDir}}\{0}"; DestDir: "{1}"; Hash: "{2}"; Flags: ignoreversion overwritereadonly uninsneveruninstall'
        ($entry -f $_.Path, "{app}$dir", $_.Hash) + "; Check: PodeCopiar('$($_.Path)', False)"
        if ($_.Path -in $sounds) {
            ($entry -f $_.Path, '{#RaizData7}\Expedicao\som', $_.Hash) + "; Check: PodeCopiar('$($_.Path)', True)"
        }
    } | Set-Content -LiteralPath 'build/arquivos.iss' -Encoding ascii
    $checks | ForEach-Object {
        "  ProcessarArquivo('$($_.Path)', '$($_.Hash)', ';$($_.Previous);');"
    } | Set-Content -LiteralPath 'build/verificacoes.iss' -Encoding ascii
    $target = "$($version.Replace('+','-'))-Windows-x64"
    $base = "Expedicao-Coletor-Desktop-$target"
    $setup = "$base-Setup"
    $out = (New-Item -ItemType Directory -Path "build/dist/Expedicao-$target" -Force).FullName
    & $ISCC --quiet --no-ide-signtools "--output-dir=$out" "--output-filename=$setup" tool/setup.iss
    if ($LASTEXITCODE) { throw "Inno Setup falhou ($LASTEXITCODE)" }
    if ((Get-Item "$out/$setup.exe").VersionInfo.ProductVersion.Trim() -ne $version) {
        throw 'Versão incorreta no instalador.'
    }
    Compress-Archive -Path "$source/*","$PSScriptRoot/LEIA-ME-ANTES-DE-ATUALIZAR.txt" -DestinationPath "$out/$base.zip" -Force
    foreach ($file in "$base.zip","$setup.exe") {
        $hash = (Get-FileHash "$out/$file" -Algorithm SHA256).Hash.ToLowerInvariant()
        Set-Content -Path "$out/$file.sha256" -Value "$hash  $file" -Encoding ascii
        Write-Output "$hash  $file"
    }
} finally {
    Pop-Location
}
