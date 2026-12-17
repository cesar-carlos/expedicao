# Teste integrado (PowerShell 7). Por padrão usa um AppId e uma raiz Data7 de teste.
param([switch]$InstaladoresReais, [string]$ISCC = "$env:ProgramFiles\Inno Setup 7\ISCC.exe")
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$build = (Get-Item -LiteralPath "$root\build").FullName
$reg = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{B66D04CC-CA3A-443C-81E0-EF461B7EED1B}_is1'
if (!$InstaladoresReais) {
    $reg = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{D5119442-4ADB-4FFB-BA09-6825E089B595}_is1'
}
$atalho = Join-Path ([Environment]::GetFolderPath('Programs')) 'Data7 Expedicao.lnk'
$versao = (Select-String -Path "$root\pubspec.yaml" -Pattern '^version: (.+)$').Matches.Groups[1].Value
$original = '1.3.0+22'
$intermediaria = '1.3.0+23'
$anterior = '1.3.0+24'
$comBackup = '1.3.0+25'
$aviso = 'LEIA-ME-ANTES-DE-ATUALIZAR.txt'
$logo = 'data\flutter_assets\assets\images\log_white.png'
$sons = 'Alert','BarcodeScan','Disconected','Error','Fail','Notification' | ForEach-Object { "som\$_.wav" }

function Confirmar-AmbienteLivre {
    if ((Test-Path -LiteralPath "HKCU:\$reg") -or (Test-Path -LiteralPath "HKLM:\$reg") -or
        ($InstaladoresReais -and ((Test-Path -LiteralPath $atalho) -or (Test-Path -LiteralPath 'C:\Data7'))) -or
        (Get-Item -LiteralPath $build).LinkType) {
        throw 'Use um ambiente isolado, sem registro ou atalho do coletor e sem redirecionar build.'
    }
}

function Obter-Pacote([string]$Numero, [string]$Sufixo) {
    $alvo = "$($Numero.Replace('+','-'))-Windows-x64"
    $nome = "Expedicao-$alvo"
    $pacote = if ($Numero -eq $versao -or $Numero -eq $comBackup) {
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
    if (!$InstaladoresReais -and $Numero -ne $versao) {
        # Recriar a instalação anterior sem tocar no registro real do Windows.
        [IO.Compression.ZipFile]::ExtractToDirectory((Obter-Pacote $Numero '.zip'), $destino, $true)
        return
    }
    $setup = if ($InstaladoresReais) { Obter-Pacote $Numero '-Setup.exe' } else { $setupTeste }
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
        if ($caminho -eq $aviso) { continue }
        if ((Get-FileHash -LiteralPath "$destino\$caminho").Hash -ne $pacotes[$Numero][$caminho]) {
            throw "Arquivo divergente em $Numero ($caminho)"
        }
    }
}

Confirmar-AmbienteLivre
$pacotes = @{}
foreach ($numero in $original, $intermediaria, $anterior, $comBackup, $versao) {
    $pacotes[$numero] = Obter-Hashes $numero
}
if ($pacotes[$versao][$aviso] -ne (Get-FileHash -LiteralPath "$root\tool\$aviso").Hash) {
    throw 'Aviso ausente ou divergente no ZIP.'
}
$null = Obter-Pacote $versao '-Setup.exe'
if (@($pacotes[$versao].Keys | Where-Object { $_ -like 'som\*' }).Count -ne $sons.Count) {
    throw 'Quantidade incorreta de sons no ZIP.'
}
foreach ($som in $sons) {
    if ($pacotes[$versao][$som] -ne (Get-FileHash -LiteralPath "$root\windows\$som").Hash) {
        throw "Som divergente no ZIP: $som"
    }
}
if (!$InstaladoresReais) {
    $ambiente = (New-Item -ItemType Directory -Path "$build\Teste Inno $([guid]::NewGuid())").FullName
    $setupTeste = "$ambiente\Teste.exe"
    $data7 = "$ambiente\Data7"
    & $ISCC --quiet --no-compression --no-ide-signtools --define=TesteIsolado "--output-dir=$ambiente" --output-filename=Teste "$root\tool\setup.iss"
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath $setupTeste)) { throw 'Falha ao compilar o teste.' }
    Write-Output "Instalador isolado em $ambiente"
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

# Exercitar a atualização portátil com pastas separadas e sem sobrescrever a antiga.
function Testar-ZipPortatil {
    $pasta = (New-Item -ItemType Directory -Path "$build\Teste ZIP $([guid]::NewGuid())").FullName
    $antiga = New-Item -ItemType Directory -Path "$pasta\Anterior\som"
    $somAnterior = "$($antiga.FullName)\Alert.wav"
    Copy-Item -LiteralPath "$root\windows\som\Fail.wav" -Destination $somAnterior
    $hashAnterior = (Get-FileHash -LiteralPath $somAnterior).Hash
    $nova = "$pasta\Nova"
    Expand-Archive -LiteralPath (Obter-Pacote $versao '.zip') -DestinationPath $nova
    foreach ($relativo in $pacotes[$versao].Keys) {
        if ((Get-FileHash -LiteralPath "$nova\$relativo").Hash -ne $pacotes[$versao][$relativo]) {
            throw "Falha na extração de $relativo"
        }
    }
    Copy-Item -LiteralPath $somAnterior -Destination "$nova\som\Alert.wav" -Force
    foreach ($arquivo in $somAnterior,"$nova\som\Alert.wav") {
        if ((Get-FileHash -LiteralPath $arquivo).Hash -ne $hashAnterior) { throw 'Som personalizado perdido.' }
    }
    Remove-Item -LiteralPath $somAnterior
    foreach ($relativo in $pacotes[$versao].Keys) { Remove-Item -LiteralPath "$nova\$relativo" }
    $destino = $pasta
    Remover-PastasVazias
    Write-Output 'ZIP extraído em nova pasta, aviso e migração da personalização OK.'
}
Testar-ZipPortatil

function Desinstalar-Coletor {
    $unins = "$destino\unins000.exe"
    if (Test-Path -LiteralPath $unins) {
        $p = Start-Process -FilePath $unins -ArgumentList '/VERYSILENT /NORESTART /SUPPRESSMSGBOXES' -WindowStyle Hidden -Wait -PassThru
        if ($p.ExitCode) { throw "Falha ao desinstalar a cópia de teste em $destino" }
    }
}

function Confirmar-Sons([string]$Pasta, [switch]$Limpar) {
    foreach ($som in $sons) {
        if ((Get-FileHash -LiteralPath "$Pasta\$som").Hash -ne $pacotes[$versao][$som]) {
            throw "Som ausente ou modificado em $Pasta\$som"
        }
    }
    if ($Limpar) {
        foreach ($som in $sons) { Remove-Item -LiteralPath "$Pasta\$som" }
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
    Confirmar-Sons $destino -Limpar
    Remover-PastasVazias
    Write-Output "Instalação em pasta $modo OK. Somente os seis sons permaneceram."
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
            Write-Output "$passo OK. $($pacotes[$versao].Count - 1) arquivos instalados conferidos."
        }
        if ($cenario -eq 'ativo') {
            Set-Content -LiteralPath "$destino\$logo" -Value 'Nova imagem depois de instalar'
            $preservados["$destino\$logo"] = (Get-FileHash -LiteralPath "$destino\$logo").Hash
        }
    } finally {
        Desinstalar-Coletor
    }
    Confirmar-AmbienteLivre
    Confirmar-Sons $destino -Limpar
    foreach ($arquivo in $preservados.Keys) {
        if ((Get-FileHash -LiteralPath $arquivo).Hash -ne $preservados[$arquivo]) {
            throw "Arquivo do usuário alterado na desinstalação ($arquivo)"
        }
        Remove-Item -LiteralPath $arquivo -Force
    }
    Remover-PastasVazias
    Write-Output "Desinstalação OK. $($preservados.Count) arquivos de controle preservados."
}

if (!$InstaladoresReais) {
    if (Test-Path -LiteralPath $data7) { throw 'Criou uma raiz Data7 sem o ERP instalado.' }
    New-Item -ItemType Directory -Path "$data7\bin" | Out-Null
    New-Item -ItemType File -Path "$data7\bin\Data7.exe" | Out-Null
    $destino = "$data7\Expedicao"
    New-Item -ItemType Directory -Path "$destino\som" | Out-Null
    Copy-Item -LiteralPath "$root\windows\som\Alert.wav" -Destination "$destino\som"
    Set-Content -LiteralPath "$destino\outro.txt" -Value 'Pasta alheia'
    Confirmar-Bloqueio
    Remove-Item -LiteralPath "$destino\outro.txt"
    foreach ($passo in 'som preexistente', 'reinstalação após desinstalar') {
        try { Instalar-Coletor $versao }
        finally { Desinstalar-Coletor }
        Confirmar-AmbienteLivre
        Confirmar-Sons $destino
        Write-Output "$passo OK."
    }

    New-Item -ItemType Directory -Path "$destino\Backups" | Out-Null
    Set-Content -LiteralPath "$destino\Backups\alheio.txt" -Value 'Não remover'
    Confirmar-Bloqueio
    Remove-Item -LiteralPath "$destino\Backups\alheio.txt"
    [IO.Directory]::Delete("$destino\Backups")

    # Destino alternativo e Data7 na raiz padrão, com dois sons personalizados distintos.
    $compartilhada = $destino
    $destino = (New-Item -ItemType Directory -Path "$ambiente\Coletor").FullName
    Instalar-Coletor $comBackup
    New-Item -ItemType Directory -Path "$destino\som" | Out-Null
    $alerta = 'som\Alert.wav'
    Set-Content -LiteralPath "$destino\$alerta" -Value 'Personalização local'
    Set-Content -LiteralPath "$compartilhada\$alerta" -Value 'Personalização do ERP'
    (Get-Item -LiteralPath "$compartilhada\$alerta").IsReadOnly = $true
    $local = (Get-FileHash -LiteralPath "$destino\$alerta").Hash
    $erp = (Get-FileHash -LiteralPath "$compartilhada\$alerta").Hash
    $extra = "$compartilhada\som\Outro.wav"
    Set-Content -LiteralPath $extra -Value 'Extra'
    $hashExtra = (Get-FileHash -LiteralPath $extra).Hash
    try {
        Instalar-Coletor $versao
        Confirmar-Sons $compartilhada
        Instalar-Coletor $versao
    } finally { Desinstalar-Coletor }
    Confirmar-AmbienteLivre
    $backups = @(Get-ChildItem -LiteralPath "$destino\Backups" -Directory)
    if ($backups.Count -ne 1) { throw 'Pasta de backup ausente ou duplicada.' }
    $pasta = $backups[0].FullName
    foreach ($item in @{"$pasta\$alerta.bak"=$local; "$pasta\Data7\Expedicao\$alerta.bak"=$erp; $extra=$hashExtra}.GetEnumerator()) {
        if ((Get-FileHash -LiteralPath $item.Key).Hash -ne $item.Value) { throw "Falha ao preservar $($item.Key)" }
        Remove-Item -LiteralPath $item.Key -Force
    }
    Confirmar-Sons $destino -Limpar
    # Reprodução da edição posterior ao backup, sem usar arquivos da instalação real.
    $destino = (New-Item -ItemType Directory -Path "$ambiente\Concorrencia").FullName
    New-Item -ItemType Directory -Path "$destino\som" | Out-Null
    $local = "$destino\som\Alert.wav"
    $externo = "$compartilhada\som\Alert.wav"
    Set-Content -LiteralPath $local -Value 'Local antes do backup'
    Set-Content -LiteralPath $externo -Value 'ERP antes do backup'
    $origem = (Get-FileHash -LiteralPath $local).Hash
    $arquivoAberto = [IO.File]::Open($externo,'Open','ReadWrite','None')
    try { Instalar-Coletor $versao -EsperarBloqueio }
    finally { $arquivoAberto.Dispose() }
    if (!(Test-Path -LiteralPath "$destino\Backups") -or (Get-FileHash -LiteralPath $local).Hash -ne $origem) {
        throw 'Esperado backup parcial e arquivo local preservado.'
    }
    $opcoes = "/CURRENTUSER /VERYSILENT /NORESTART /NOCLOSEAPPLICATIONS /SUPPRESSMSGBOXES /NOICONS /DIR=""$destino"""
    try {
        $p = Start-Process -FilePath $setupTeste -ArgumentList $opcoes -WindowStyle Hidden -PassThru
        $limite = (Get-Date).AddSeconds(40)
        while (![IO.File]::Exists("$destino\app_expedicao.exe") -and !$p.HasExited -and (Get-Date) -lt $limite) {
            Start-Sleep -Milliseconds 5
        }
        Set-Content -LiteralPath $externo -Value 'ERP editado durante a cópia'
        $novo = (Get-FileHash -LiteralPath $externo).Hash
        $p.WaitForExit()
        if ($p.ExitCode -ne 27 -or (Get-FileHash -LiteralPath $externo).Hash -ne $novo) {
            throw "A edição concorrente não interrompeu a instalação com código 27 ($($p.ExitCode))."
        }
        Instalar-Coletor $versao
        Confirmar-Sons $compartilhada
    } finally { Desinstalar-Coletor }
    Confirmar-AmbienteLivre
    try { Instalar-Coletor $versao }
    finally { Desinstalar-Coletor }
    Confirmar-AmbienteLivre
    $copias = @(Get-ChildItem -LiteralPath "$destino\Backups" -Recurse -File -Filter 'Alert.wav.bak')
    $hashes = $copias | Get-FileHash | Select-Object -ExpandProperty Hash
    if ($novo -notin $hashes -or $origem -notin $hashes) { throw 'Backup perdido ao retomar.' }
    foreach ($copia in $copias) { Remove-Item -LiteralPath $copia.FullName }
    Confirmar-Sons $destino -Limpar
    Remover-PastasVazias
    Write-Output 'Backup parcial, edição durante a cópia e reinstalação com som e Backups OK.'
    Confirmar-Sons $compartilhada -Limpar
    Remove-Item -LiteralPath "$data7\bin\Data7.exe", $setupTeste
    $destino = $ambiente
    Remover-PastasVazias
    Write-Output 'Build 25, sons locais e compartilhados, backup, reinstalação e desinstalação OK.'
}
