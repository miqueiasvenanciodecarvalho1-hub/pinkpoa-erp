# PinkPoa — robô do Audience: só gera quando pedido pelo sistema ou no horário definido pelo administrador (o servidor cria o pedido no horário). Fica ESCUTANDO os pedidos do sistema ("🤖 Gerar agora" / "Buscar marcados") e começa em segundos.
# v2.14.435: a tarefa agendada (a cada 10 min) só garante que a escuta esteja ligada; a escuta pergunta ao sistema sem parar
# (o sistema segura a pergunta até 25 s e responde na hora em que chega um pedido).
# Baixado de https://www.pinkpoafinanceiro.com.br/robo/ (manual: app > Importação > 🤖 Robô do Audience).
# Instalar (uma vez, no computador do robô; o comando pronto, com a chave, aparece no app):
#   powershell -ExecutionPolicy Bypass -File robo_pedidos.ps1 -Instalar -Token rb_...
# A chave do robô fica só em C:\PINKPOA\robo.token (nunca no site). Ela só serve para ver/responder pedidos.
param([switch]$Instalar, [string]$Token)
$pasta = 'C:\PINKPOA'
$api   = 'https://pinkpoa-api.onrender.com'
$tarefa = 'PinkPoa robo pedidos'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

if ($Instalar) {
  if ($Token -notmatch '^rb_[A-Za-z0-9_-]{20,}$') { Write-Host 'Informe -Token rb_... (copie o comando pronto no app).'; exit 1 }
  New-Item -ItemType Directory -Force $pasta, (Join-Path $pasta 'logs') | Out-Null
  Set-Content (Join-Path $pasta 'robo.token') $Token -Encoding ASCII
  Invoke-WebRequest 'https://www.pinkpoafinanceiro.com.br/robo/robo_pedidos.ps1' -OutFile (Join-Path $pasta 'robo_pedidos.ps1') -UseBasicParsing
  $cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$pasta\robo_pedidos.ps1`""
  schtasks /Create /TN $tarefa /SC MINUTE /MO 10 /IT /F /TR $cmd | Out-Host
  Write-Host ''
  Write-Host 'Pronto: o robô fica escutando os pedidos do sistema e começa em segundos (a tarefa religa a escuta a cada 10 min, com o Windows ligado e o usuário logado).'
  schtasks /Run /TN $tarefa | Out-Null   # liga a escuta agora (não gera nada: só espera um pedido do sistema)
  Write-Host 'Escuta ligada. O robô só gera quando alguém pedir pelo sistema.'
  exit 0
}

$tkf = Join-Path $pasta 'robo.token'; if (-not (Test-Path $tkf)) { exit 0 }
$tk = (Get-Content $tkf -Raw).Trim(); $h = @{ 'X-Robo-Token' = $tk }
$logs = Join-Path $pasta 'logs'; New-Item -ItemType Directory -Force $logs | Out-Null
function Log($m) { Add-Content (Join-Path $logs 'pedidos.log') ('{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date), $m) -Encoding UTF8 }

# ---------- escuta: uma só por computador ----------
$mx = New-Object System.Threading.Mutex($false, 'Global\PinkPoaRoboEscuta')
if (-not $mx.WaitOne(0)) { exit 0 }   # já tem uma escuta ligada
Log 'escuta ligada'
$pc = $env:COMPUTERNAME
function Rodando { @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*gerar_tudo.ps1*' }).Count -gt 0 }
function Perguntar($espera, $oc) { Invoke-RestMethod -Uri ("$api/robo/pedido?pc={0}&ocupado={1}&espera={2}" -f $pc, $oc, $espera) -Headers $h -TimeoutSec 60 }
$falhas = 0
while ($true) {
  try {
    # geração rodando (pelo atalho)? só dá sinal de vida, sem pegar pedido
    if (Rodando) { Perguntar 0 1 | Out-Null; Start-Sleep 30; continue }
    $r = Perguntar 25 0; $falhas = 0
  } catch {
    $falhas++; if ($falhas -eq 1 -or $falhas % 30 -eq 0) { Log ("sem resposta do sistema: " + $_.Exception.Message) }
    Start-Sleep ([Math]::Min(60, 5 * $falhas)); continue
  }
  if (-not $r.pedido) { continue }

  $p = $r.pedido; Log ("pedido {0} ({1}) — gerando" -f $p.id, $p.tipo)
  $a = "-NoProfile -ExecutionPolicy Bypass -File `"$pasta\gerar_tudo.ps1`""; if ($p.tipo -eq 'completo') { $a += ' -Completo' }
  # "somente" = só os programas marcados no app (o sistema já validou: vpNNNNxx separados por vírgula)
  if ($p.tipo -eq 'somente') {
    $progs = @(([string]$p.programas) -split ',' | Where-Object { $_ -match '^vp\d{4}[a-z]{2}$' })
    if ($progs.Count) { $a += ' -Importar -Somente ' + ($progs -join ',') } else { $a = $null; Log "pedido $($p.id) sem programa válido" }
  }
  # uma vez por dia, antes de gerar: baixa a versão nova do gerar_tudo/login (ex.: programa novo na rotina do dia), sem reinstalar
  $marca = Join-Path $pasta 'scripts_atualizados.txt'; $hoje = Get-Date -Format 'yyyy-MM-dd'
  if ($a -and (-not (Test-Path $marca) -or ((Get-Content $marca -Raw).Trim() -ne $hoje))) {
    foreach ($f in 'gerar_tudo.ps1', 'login_audience.ps1') {
      try { $tmp = Join-Path $env:TEMP ('pinkpoa_' + $f)
        Invoke-WebRequest ('https://www.pinkpoafinanceiro.com.br/robo/' + $f + '?v=' + (Get-Date -Format yyyyMMddHHmm)) -OutFile $tmp -UseBasicParsing -TimeoutSec 60
        if ((Get-Item $tmp).Length -gt 1000) { Copy-Item $tmp (Join-Path $pasta $f) -Force } }
      catch { Log ("não atualizei $f : " + $_.Exception.Message) } }
    Set-Content $marca $hoje -Encoding ASCII; Log 'scripts do robô atualizados'
  }
  $ok = $false
  if ($a) {
    try {
      $proc = Start-Process powershell.exe -ArgumentList $a -PassThru -WindowStyle Minimized
      # enquanto gera, continua dando sinal de vida (o app mostra "gerando agora")
      while (-not $proc.HasExited) { try { Perguntar 0 1 | Out-Null } catch { }; Start-Sleep 60 }
      $proc.WaitForExit(); $ok = ($proc.ExitCode -eq 0)
    } catch { Log ("não abriu o gerar_tudo: " + $_.Exception.Message) }
  }
  $lf = Join-Path $logs ((Get-Date -Format 'yyyy-MM-dd') + '.log'); $cauda = ''
  if (Test-Path $lf) { $cauda = (Get-Content $lf -Tail 60 -Encoding UTF8) -join "`n" }
  $body = @{ id = $p.id; ok = $ok; resumo = $cauda } | ConvertTo-Json -Compress
  try { Invoke-RestMethod -Uri "$api/robo/resultado" -Method Post -Headers $h -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 120 | Out-Null }
  catch { Log ("não consegui devolver o resultado: " + $_.Exception.Message) }
  Log ("pedido {0} terminado: {1}" -f $p.id, $(if ($ok) { 'OK' } else { 'ERRO' }))
}
