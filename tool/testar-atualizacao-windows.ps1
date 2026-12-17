# Teste integrado (PowerShell 7). Use uma estação sem instalação registrada.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$build = (Get-Item -LiteralPath "$root\build").FullName
$reg = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{B66D04CC-CA3A-443C-81E0-EF461B7EED1B}_is1'
$atalho = Join-Path ([Environment]::GetFolderPath('Programs')) 'Data7 Expedicao.lnk'
$versao = (Select-String -Path "$root\pubspec.yaml" -Pattern '^version: (.+)$').Matches.Groups[1].Value
$original = '1.3.0+22'
$intermediaria = '1.3.0+23'
$anterior = '1.3.0+24'
$logo = 'data\flutter_assets\assets\images\log_white.png'

function Confirmar-AmbienteLivre {
    if ((Test-Path -LiteralPath "HKCU:\$reg") -or (Test-Path -LiteralPath "HKLM:\$reg") -or
        (Test-Path -LiteralPath $atalho) -or (Get-Item -LiteralPath $build).LinkType) {
        throw 'Use um ambiente isolado, sem registro ou atalho do coletor e sem redirecionar build.'
    }
}

function Obter-Pacote([string]$Numero, [string]$Sufixo) {
    $alvo = "$($Numero.Replace('+','-'))-Windows-x64"
    $nome = "Expedicao-$alvo"
    $pacote = if ($Numero -eq $versao -and $Sufixo -eq '-Setup.exe') {
        "Expedicao-Coletor-Desktop-$alvo"
    } else {
        $nome
    }
    $arquivo = "$build\dist\$nome\$pacote$Sufixo"
    $hash = (Get-FileHash -LiteralPath $arquivo).Hash
    if ((Get-Content -LiteralPath "$arquivo.sha256" -Raw).Trim() -ne "$hash  $pacote$Sufixo") {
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

function Instalar-Coletor([string]$Numero, [switch]$EsperarBloqueio) {
    $setup = Obter-Pacote $Numero '-Setup.exe'
    $opcoes = "/CURRENTUSER /VERYSILENT /NORESTART /NOCLOSEAPPLICATIONS /SUPPRESSMSGBOXES /NOICONS /DIR=""$destino"""
    $p = Start-Process -FilePath $setup -ArgumentList $opcoes -WindowStyle Hidden -PassThru -Wait
    if ($EsperarBloqueio) {
        if ($p.ExitCode -ne 7) { throw "Esperado bloqueio antes da cópia. Código recebido $($p.ExitCode)" }
        return
    }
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
foreach ($numero in $original, $intermediaria, $anterior, $versao) {
    $pacotes[$numero] = Obter-Hashes $numero
}
$obsoletos = @($pacotes[$original].Keys | Where-Object { !$pacotes[$intermediaria].ContainsKey($_) })
if ($obsoletos.Count -ne 11) { throw 'Diferença inesperada entre os pacotes de referência.' }

function Obter-Inventario {
    Get-ChildItem -LiteralPath $destino -Force -Recurse -File | Sort-Object FullName | ForEach-Object {
        "$($_.FullName) $($_.Attributes) $((Get-FileHash -LiteralPath $_.FullName).Hash)"
    }
}

function Confirmar-Bloqueio {
    $antes = Obter-Inventario
    Instalar-Coletor $versao -EsperarBloqueio
    if (Compare-Object $antes (Obter-Inventario)) { throw 'O bloqueio não preservou os arquivos da pasta.' }
}

# Pasta alheia com os mesmos nomes dos dois identificadores e de um recurso do coletor.
$destino = (New-Item -ItemType Directory -Path "$build\Teste Inno $([guid]::NewGuid())").FullName
New-Item -ItemType Directory -Path (Split-Path "$destino\$logo") | Out-Null
$alheios = 'app_expedicao.exe','data\app.so',$logo
foreach ($arquivo in $alheios) { Set-Content -LiteralPath "$destino\$arquivo" -Value 'Outro aplicativo' }
Confirmar-Bloqueio
Confirmar-AmbienteLivre
foreach ($arquivo in $alheios) { Remove-Item -LiteralPath "$destino\$arquivo" }
Write-Output 'Pasta de outro aplicativo recusada e arquivos preservados.'

function Remover-PastasVazias {
    # Qualquer sobra inesperada reprova o teste.
    $pastas = Get-ChildItem -LiteralPath $destino -Directory -Force -Recurse | Sort-Object FullName -Descending
    foreach ($pasta in $pastas) { [IO.Directory]::Delete($pasta.FullName) }
    [IO.Directory]::Delete($destino)
}
Remover-PastasVazias

function Desinstalar-Coletor {
    $unins = "$destino\unins000.exe"
    if (Test-Path -LiteralPath $unins) {
        $p = Start-Process -FilePath $unins -ArgumentList '/VERYSILENT /NORESTART /SUPPRESSMSGBOXES' -WindowStyle Hidden -Wait -PassThru
        if ($p.ExitCode) { throw "Falha ao desinstalar a cópia de teste em $destino" }
    }
}

foreach ($modo in 'nova', 'vazia') {
    Confirmar-AmbienteLivre
    $destino = "$build\Teste Inno $([guid]::NewGuid())"
    if (Test-Path -LiteralPath $destino) { throw 'Pasta de teste já existente.' }
    if ($modo -eq 'vazia') { New-Item -ItemType Directory -Path $destino | Out-Null }
    try { Instalar-Coletor $versao }
    finally { Desinstalar-Coletor }
    Confirmar-AmbienteLivre
    if (Test-Path -LiteralPath $destino) { Remover-PastasVazias }
    Write-Output "Instalação em pasta $modo e desinstalação sem arquivos residuais OK."
}

foreach ($cenario in 'direto', 'intermediario', 'personalizado', 'ativo') {
    Confirmar-AmbienteLivre
    $destino = (New-Item -ItemType Directory -Path "$build\Teste Inno $([guid]::NewGuid())").FullName
    Write-Output "Cenário $cenario em $destino"
    $preservados = @{}
    try {
        if ($cenario -eq 'ativo') {
            Instalar-Coletor $anterior
            Set-Content -LiteralPath "$destino\$logo" -Value 'Logo local somente leitura'
            (Get-Item -LiteralPath "$destino\$logo").IsReadOnly = $true
            $hashLogo = (Get-FileHash -LiteralPath "$destino\$logo").Hash
            # O arquivo impede criar a pasta de backup. Nada pode ser substituído.
            Set-Content -LiteralPath "$destino\Backups" -Value 'Não substituir'
            Confirmar-Bloqueio
            Remove-Item -LiteralPath "$destino\Backups"
            $externa = (New-Item -ItemType Directory -Path "$build\Teste Inno $([guid]::NewGuid())").FullName
            $juncao = New-Item -ItemType Junction -Path "$destino\Backups" -Target $externa
            try { Confirmar-Bloqueio }
            finally { $juncao.Delete() }
            [IO.Directory]::Delete($externa)
            Write-Output 'Falha no backup interrompeu a instalação sem alterar o pacote anterior.'
        } else {
            Instalar-Coletor $original
            if ($cenario -ne 'direto') { Instalar-Coletor $intermediaria }
            foreach ($caminho in $obsoletos) {
                if ((Get-FileHash -LiteralPath "$destino\$caminho").Hash -ne $pacotes[$original][$caminho]) {
                    throw "Original ausente antes da atualização ($caminho)"
                }
            }
            $copia = "$destino\background.png"
            $imagem = "$destino\data\flutter_assets\assets\images\background.png"
            Copy-Item -LiteralPath $imagem -Destination $copia
            $preservados[$copia] = (Get-FileHash -LiteralPath $copia).Hash
        }
        $extra = "$destino\preferencias-local.txt"
        Set-Content -LiteralPath $extra -Value 'Preservar configurações'
        $preservados[$extra] = (Get-FileHash -LiteralPath $extra).Hash
        if ($cenario -eq 'personalizado') {
            Set-Content -LiteralPath $imagem -Value 'Imagem alterada pelo usuário'
            $preservados[$imagem] = (Get-FileHash -LiteralPath $imagem).Hash
        }
        foreach ($passo in 'atualização', 'reinstalação') {
            Instalar-Coletor $versao
            if ($cenario -eq 'ativo') {
                $copias = @(Get-ChildItem -LiteralPath "$destino\Backups" -File -Recurse -Force)
                if ($copias.Count -ne 1 -or !$copias[0].FullName.EndsWith("\$logo.bak")) {
                    throw "Backup ausente ou duplicado na $passo"
                }
                $preservados[$copias[0].FullName] = $hashLogo
            } elseif (Test-Path -LiteralPath "$destino\Backups") {
                throw 'Backup inesperado de arquivos originais.'
            }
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
        if ($cenario -eq 'ativo') {
            Set-Content -LiteralPath "$destino\$logo" -Value 'Nova imagem depois de instalar'
            $preservados["$destino\$logo"] = (Get-FileHash -LiteralPath "$destino\$logo").Hash
        }
    } finally {
        Desinstalar-Coletor
    }
    Confirmar-AmbienteLivre
    foreach ($arquivo in $preservados.Keys) {
        if ((Get-FileHash -LiteralPath $arquivo).Hash -ne $preservados[$arquivo]) {
            throw "Arquivo do usuário alterado na desinstalação ($arquivo)"
        }
        Remove-Item -LiteralPath $arquivo -Force
    }
    Remover-PastasVazias
    Write-Output "Desinstalação OK. $($preservados.Count) arquivos de controle preservados."
}
