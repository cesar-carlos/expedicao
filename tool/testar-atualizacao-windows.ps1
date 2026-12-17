# Teste integrado (PowerShell 7). Use uma estação sem instalação registrada.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$build = (Get-Item -LiteralPath "$root\build").FullName
$reg = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{B66D04CC-CA3A-443C-81E0-EF461B7EED1B}_is1'
$atalho = Join-Path ([Environment]::GetFolderPath('Programs')) 'Data7 Expedicao.lnk'
$versao = (Select-String -Path "$root\pubspec.yaml" -Pattern '^version: (.+)$').Matches.Groups[1].Value
$original = '1.3.0+22'
$intermediaria = '1.3.0+23'

function Confirmar-AmbienteLivre {
    if ((Test-Path -LiteralPath "HKCU:\$reg") -or (Test-Path -LiteralPath "HKLM:\$reg") -or
        (Test-Path -LiteralPath $atalho) -or (Get-Item -LiteralPath $build).LinkType) {
        throw 'Use um ambiente isolado, sem registro ou atalho do coletor e sem redirecionar build.'
    }
}

function Obter-Pacote([string]$Numero, [string]$Sufixo) {
    $nome = "Expedicao-$($Numero.Replace('+','-'))-Windows-x64"
    $arquivo = "$build\dist\$nome\$nome$Sufixo"
    $hash = (Get-FileHash -LiteralPath $arquivo).Hash
    if ($hash -ne (Get-Content -LiteralPath "$arquivo.sha256").Split(' ')[0]) {
        throw "SHA-256 divergente em $arquivo"
    }
    return $arquivo
}

function Obter-Hashes([string]$Numero) {
    $zip = [IO.Compression.ZipFile]::OpenRead((Obter-Pacote $Numero '.zip'))
    $lista = @{}
    try {
        foreach ($entrada in $zip.Entries) {
            if (!$entrada.Name) { continue }
            $stream = $entrada.Open()
            try { $lista[$entrada.FullName.Replace('/', '\')] = (Get-FileHash -InputStream $stream).Hash }
            finally { $stream.Dispose() }
        }
    } finally { $zip.Dispose() }
    return $lista
}

function Instalar-Coletor([string]$Numero) {
    $setup = Obter-Pacote $Numero '-Setup.exe'
    $opcoes = "/CURRENTUSER /VERYSILENT /NORESTART /NOCLOSEAPPLICATIONS /SUPPRESSMSGBOXES /NOICONS /DIR=""$destino"""
    $p = Start-Process -FilePath $setup -ArgumentList $opcoes -WindowStyle Hidden -PassThru -Wait
    if ($p.ExitCode -or (Get-Item -LiteralPath "$destino\app_expedicao.exe").VersionInfo.ProductVersion -ne $Numero) {
        throw "Falha ao instalar $Numero"
    }
    foreach ($caminho in $pacotes[$Numero].Keys) {
        if ((Get-FileHash -LiteralPath "$destino\$caminho").Hash -ne $pacotes[$Numero][$caminho]) {
            throw "Arquivo divergente em $Numero ($caminho)"
        }
    }
}

Confirmar-AmbienteLivre
$pacotes = @{}
foreach ($numero in $original, $intermediaria, $versao) {
    $pacotes[$numero] = Obter-Hashes $numero
}
$obsoletos = @($pacotes[$original].Keys | Where-Object { !$pacotes[$intermediaria].ContainsKey($_) })
if ($obsoletos.Count -ne 11) { throw 'Diferença inesperada entre os pacotes de referência.' }

foreach ($cenario in 'direto', 'intermediario', 'personalizado') {
    Confirmar-AmbienteLivre
    $destino = (New-Item -ItemType Directory -Path "$build\Teste Inno $([guid]::NewGuid())").FullName
    Write-Output "Cenário $cenario em $destino"
    $preservados = @{}
    try {
        Instalar-Coletor $original
        if ($cenario -ne 'direto') { Instalar-Coletor $intermediaria }
        foreach ($caminho in $obsoletos) {
            if ((Get-FileHash -LiteralPath "$destino\$caminho").Hash -ne $pacotes[$original][$caminho]) {
                throw "Original ausente antes da atualização ($caminho)"
            }
        }
        $extra = "$destino\preferencias-local.txt"
        Set-Content -LiteralPath $extra -Value 'Preservar configurações'
        $preservados[$extra] = (Get-FileHash -LiteralPath $extra).Hash
        $copia = "$destino\background.png"
        $imagem = "$destino\data\flutter_assets\assets\images\background.png"
        Copy-Item -LiteralPath $imagem -Destination $copia
        $preservados[$copia] = (Get-FileHash -LiteralPath $copia).Hash
        if ($cenario -eq 'personalizado') {
            Set-Content -LiteralPath $imagem -Value 'Imagem alterada pelo usuário'
            $preservados[$imagem] = (Get-FileHash -LiteralPath $imagem).Hash
        }
        foreach ($passo in 'atualização', 'reinstalação') {
            Instalar-Coletor $versao
            foreach ($caminho in $obsoletos) {
                $arquivo = "$destino\$caminho"
                if (!$preservados.ContainsKey($arquivo) -and (Test-Path -LiteralPath $arquivo)) {
                    throw "Obsoleto encontrado após $passo ($caminho)"
                }
            }
            foreach ($arquivo in $preservados.Keys) {
                if ((Get-FileHash -LiteralPath $arquivo).Hash -ne $preservados[$arquivo]) {
                    throw "Arquivo do usuário alterado na $passo ($arquivo)"
                }
            }
            Write-Output "$passo OK. $($pacotes[$versao].Count) arquivos conferidos."
        }
    } finally {
        $unins = "$destino\unins000.exe"
        if (Test-Path -LiteralPath $unins) {
            $p = Start-Process -FilePath $unins -ArgumentList '/VERYSILENT /NORESTART /SUPPRESSMSGBOXES' -WindowStyle Hidden -Wait -PassThru
            if ($p.ExitCode) { throw "Falha ao desinstalar a cópia de teste em $destino" }
        }
    }
    Confirmar-AmbienteLivre
    foreach ($arquivo in $preservados.Keys) {
        if ((Get-FileHash -LiteralPath $arquivo).Hash -ne $preservados[$arquivo]) {
            throw "Arquivo do usuário alterado na desinstalação ($arquivo)"
        }
        Remove-Item -LiteralPath $arquivo
    }
    # Remover só diretórios vazios. Qualquer sobra inesperada reprova o teste.
    $pastas = Get-ChildItem -LiteralPath $destino -Directory -Force -Recurse | Sort-Object FullName -Descending
    foreach ($pasta in $pastas) { [IO.Directory]::Delete($pasta.FullName) }
    [IO.Directory]::Delete($destino)
    Write-Output "Desinstalação OK. $($preservados.Count) arquivos de controle preservados."
}
