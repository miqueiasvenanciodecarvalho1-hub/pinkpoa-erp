# PinkPoa — robô do Audience. Baixado de https://www.pinkpoafinanceiro.com.br/robo/ (manual: app > Automação).
# Robô diário Pink Poá: gera todas as exportações do Audience (VerUP) e copia os arquivos para C:\PINKPOA\EXPORT
# (pasta que o app pinkpoafinanceiro.com.br importa em Importação > varredura da pasta).
#
# No fim abre https://www.pinkpoafinanceiro.com.br/#importar, que importa sozinho os arquivos novos.
# Uma vez só, no Chrome: PinkPoa > Importação > Conectar pasta > C:\PINKPOA\EXPORT > "Permitir em todas as visitas".
# Requisitos: PC ligado, Windows DESBLOQUEADO (o robô usa teclado/mouse), tela 1920x1080.
# Não mexer no mouse/teclado enquanto roda (~15 min).
# Log: C:\PINKPOA\logs\AAAA-MM-DD.log  ·  prints de erro: C:\PINKPOA\logs\erro_*.png
param(
  [string[]]$Somente,   # ex.: -Somente vp1252ex,vp1352ex  (testes)
  [switch]$Completo,    # roda TODOS os programas (cadastros, produtos, estoques...) em vez da rotina diária
  [switch]$Importar     # com -Somente: abre o PinkPoa com #importar no fim (pedido feito pelo app)
)
# Rotina diária: vp1252ex e vp4254ex de 01/01 do ano atual até hoje; vp1352ex e vp3353ex (matérias-primas) completos
# (o Contas a Receber é a foto da carteira — filtrar por data apagaria títulos antigos ainda em aberto).
$diario = 'vp1252ex', 'vp1352ex', 'vp4254ex', 'vp3353ex', 'vp1155ex', 'vp4151ex', 'vp4251ex', 'vp1251ex'   # vp3353ex = matérias-primas; vp1155ex = movimentos do banco (vpbanc3, Conciliação); vp4151ex/vp4251ex/vp1251ex = clientes, representantes, naturezas
$inicioAno = '0101' + (Get-Date).Year   # ddMMyyyy digitado na tela vpdatas

$ErrorActionPreference = 'Stop'
# dados da empresa ficam em C:\PINKPOA\robo.conf (criado pelo instalar_robo.ps1; não vai para o site)
$cfg = @{ Empresa = ''; Usuario = ''; Filial = '1' }
if (Test-Path 'C:\PINKPOA\robo.conf') { Get-Content 'C:\PINKPOA\robo.conf' | Where-Object { $_ -match '^\s*(\w+)\s*=\s*(.*)$' } | ForEach-Object { $cfg[$matches[1]] = $matches[2].Trim() } }
if (-not $cfg.Empresa) { throw 'Falta C:\PINKPOA\robo.conf (Empresa=...). Rode o instalar_robo.ps1.' }
$emp     = $cfg.Empresa
$arq     = 'C:\Audience\arq'
$destino = 'C:\PINKPOA\EXPORT'
$extras  = 'C:\PINKPOA\EXTRAS'
$logs    = 'C:\PINKPOA\logs'
New-Item -ItemType Directory -Force $destino, $extras, $logs | Out-Null
$log = Join-Path $logs ((Get-Date -Format 'yyyy-MM-dd') + '.log')
function Log($m) { $l = '{0:HH:mm:ss} {1}' -f (Get-Date), $m; Write-Host $l; Add-Content $log $l -Encoding UTF8 }

# ---------- programas ----------
# Exportação simples: abre, aperta F9=Ok em cada tela (seleções padrão = tudo), espera o zip.
$simples = 'vp1252ex','vp1352ex','vp1155ex','vp1251ex','vp4151ex','vp4251ex','vp3556ex','vp3577ex','vp3351ex','vp3353ex'
# Arquivo do app  <-  programa que gera a versão COMPLETA dele
# (o mesmo nome sai em vários zips; ex.: o vpdpcl1 do vp1155ex é parcial — nunca usar)
$mapa = [ordered]@{
  'vpfatu1.csv'  = 'vp1252ex'; 'vpfatu2.csv' = 'vp1252ex'
  'vpdpcl1.csv'  = 'vp1352ex'; 'vpdpcl2.csv' = 'vp1352ex'
  'vpbanc3.csv'  = 'vp1155ex'; 'vpdocx1.csv' = 'vp1155ex'
  'vpclie1.csv'  = 'vp4151ex'
  'vprepr1.csv'  = 'vp4251ex'
  'vpnatu1.csv'  = 'vp1251ex'
  'vpprod1.csv'  = 'vp3556ex'; 'vpprod4.csv' = 'vp3556ex'
  'vp3577ex.csv' = 'vp3577ex'
  'vpmate1.csv'  = 'vp3353ex'; 'vpmate2.csv' = 'vp3353ex'; 'vpmate3.csv' = 'vp3353ex'; 'vpmate6.csv' = 'vp3353ex'   # matérias-primas
}

# ---------- janelas, mouse, teclado ----------
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, UIAutomationClient, UIAutomationTypes
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices; using System.Collections.Generic;
public static class PkWin {
  delegate bool EP(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EP f, IntPtr l);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(int f, int x, int y, int d, int e);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  public static Dictionary<string,IntPtr> Janelas() { var r = new Dictionary<string,IntPtr>(); EnumWindows((h,l)=>{ if (IsWindowVisible(h)) { var sb=new StringBuilder(300); GetWindowText(h,sb,300); if (sb.Length>0 && !r.ContainsKey(sb.ToString())) r[sb.ToString()]=h; } return true; }, IntPtr.Zero); return r; }
}
'@ -ErrorAction SilentlyContinue
[PkWin]::SetProcessDPIAware() | Out-Null
$ws = New-Object -ComObject WScript.Shell

function Titulos { [PkWin]::Janelas().Keys }
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public class PkFrente2 { [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow(); [DllImport("user32.dll")] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  public static string Titulo() { var s = new StringBuilder(256); GetWindowText(GetForegroundWindow(), s, 256); return s.ToString(); } }
'@
function PkFrenteTitulo { [PkFrente2]::Titulo() }
function Achar($padrao) { Titulos | Where-Object { $_ -like $padrao } | Select-Object -First 1 }
function Clica($x, $y) { [PkWin]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -Milliseconds 150; [PkWin]::mouse_event(2,0,0,0,0); [PkWin]::mouse_event(4,0,0,0,0); Start-Sleep -Milliseconds 300 }
function Ativa($t) { for ($k = 0; $k -lt 20; $k++) { if ($ws.AppActivate($t)) { Start-Sleep -Milliseconds 400; return $true }; Start-Sleep -Milliseconds 500 }; return $false }
function Print($nome) {
  $b = [System.Windows.Forms.SystemInformation]::VirtualScreen
  $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height; $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size); $f = Join-Path $logs ("erro_{0:yyyyMMdd_HHmmss}_{1}.png" -f (Get-Date), $nome)
  $bmp.Save($f, [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose(); Log "print: $f"
}
function FechaViewer { if ($ws.AppActivate('Audience Viewer')) { Start-Sleep -Milliseconds 400; $ws.SendKeys('%{F4}'); Start-Sleep 1 } }
function ApertaF9($titulo) {
  # acha o botão "F9=Ok" da janela e clica nele; sem botão, manda a tecla F9
  $h = [PkWin]::Janelas()[$titulo]; if (-not $h) { return }
  $el = [System.Windows.Automation.AutomationElement]::FromHandle($h)
  $c = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, 'F9=Ok')
  $bt = $el.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $c)
  Ativa $titulo | Out-Null
  if ($bt) { $r = $bt.Current.BoundingRectangle; Clica ([int]($r.X + $r.Width/2)) ([int]($r.Y + $r.Height/2)) } else { $ws.SendKeys('{F9}') }
}
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class PkMsg { [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l); }
'@ -ErrorAction SilentlyContinue
function TelasParadas { @(Titulos | Where-Object { $_ -like 'vp*' -and $_ -notlike 'VerUP*' -and $_ -notlike 'vpregix*' -and (TemF9 $_) }) }
function LimpaTelas {
  # fecha telas de seleção/datas que ficaram abertas (têm F9=Ok = não estão processando); nunca mexe em tela processando
  for ($r = 1; $r -le 4; $r++) {
    $ps = TelasParadas; if (-not $ps.Count) { return }
    foreach ($t in $ps) {
      Log "  fechando tela parada: $t"
      # só ESC: o X (WM_CLOSE) na tela do programa fecha o Audience inteiro (visto em 04/12/2026)
      if (Ativa $t) { $ws.SendKeys('{ESC}') }
      Start-Sleep 1
    }
    Start-Sleep 1
  }
  if ((TelasParadas).Count) { Print 'tela_presa'; throw "Tela presa que não fecha: $((TelasParadas) -join ' | ')" }
}
function GaranteAudience {
  # se o Audience fechou no meio (erro), entra de novo antes da próxima tentativa
  if (Achar 'VerUP*') { return }
  Log '  Audience fechado — entrando de novo'
  & 'C:\PINKPOA\login_audience.ps1'
  if (-not (Achar 'VerUP*')) { throw 'Não consegui entrar no Audience de novo.' }
}
function AbrePrograma($p) {
  # campo ao lado do botão EXECUTAR (janela principal maximizada em 1920x1080)
  FechaViewer
  LimpaTelas   # tela parada de um programa que falhou (ex.: vpsel do vp4254ex) bloqueia todos os seguintes
  $t = Achar 'VerUP*'; if (-not $t) { throw 'Janela principal do Audience não encontrada.' }
  [PkWin]::ShowWindow([PkWin]::Janelas()[$t], 3) | Out-Null   # maximiza
  Ativa $t | Out-Null
  # até 2 tentativas: logo depois do login o Audience às vezes ainda não aceita o primeiro programa
  for ($tent = 1; $tent -le 2; $tent++) {
    Ativa $t | Out-Null
    # vpwait = aviso do Audience que fecha sozinho: espera até 60 s
    for ($w = 0; $w -lt 60 -and ((PkFrenteTitulo) -like 'vpwait*'); $w++) { Start-Sleep 1; Ativa $t | Out-Null }
    if ((Achar 'VerUP*') -and -not ((PkFrenteTitulo) -like 'VerUP*')) { throw "Parei: a janela da frente não é o Audience — alguém está usando o computador." }
    Clica 1343 208
    $ws.SendKeys("{HOME}+{END}$p~")
    for ($k = 0; $k -lt 12; $k++) { Start-Sleep 1; $j = Achar "$p*"; if ($j) { return $j } }
  }
  Print $p; throw "A tela do $p não abriu."
}
function TemF9($titulo) {
  # telas de seleção/datas têm o botão "F9=Ok"; a tela de andamento (processando) não tem
  $h = [PkWin]::Janelas()[$titulo]; if (-not $h) { return $false }
  $el = [System.Windows.Automation.AutomationElement]::FromHandle($h)
  $c = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, 'F9=Ok')
  return [bool]$el.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $c)
}
function EsperaZip($p, $ini, [switch]$AjudaF9, [string]$Ext = 'zip') {
  # espera o zip; enquanto houver janela do programa/vpregix, está processando.
  $parada = 0; $f9 = 0; $nada = 0
  while ($true) {
    Start-Sleep 5
    $z = Get-ChildItem $arq -Filter "$($emp)_*_$($p)_*.$Ext" | Where-Object { $_.LastWriteTime -gt $ini } | Sort-Object LastWriteTime | Select-Object -Last 1
    if ($z) {
      # espera a tela do programa fechar antes de seguir
      for ($k = 0; $k -lt 24 -and (Achar "$p*"); $k++) { Start-Sleep 5 }
      Start-Sleep 3; return $z
    }
    $tit = Titulos
    $doProg = $tit | Where-Object { $_ -like "$p*" -or $_ -like 'vpdatas*' -or $_ -like 'vpsel*' -or $_ -like 'vptbprec*' -or $_ -like 'vpregix*' }   # vptbprec = tabela de custo do vp3752 (1 = CUSTO, já vem preenchida)
    if (-not $doProg) { $nada += 5 } else { $nada = 0 }
    $comF9 = $doProg | Where-Object { $_ -notlike 'vpregix*' -and (TemF9 $_) } | Select-Object -First 1
    if ($comF9) { $parada += 5 } else { $parada = 0 }
    if ($AjudaF9 -and $comF9 -and $parada -ge 10 -and $f9 -lt 4) { $f9++; Log "  tela '$comF9' -> F9"; ApertaF9 $comF9; $parada = 0 }
    if ($parada -ge 60 -or $nada -ge 60 -or ((Get-Date) - $ini).TotalMinutes -gt 30) { Print $p; throw "O $Ext do $p não apareceu. Janelas: $($tit -join ' | ')" }
  }
}

# ---------- etapas ----------
function GeraSimples($p) {
  $ini = Get-Date
  $j = AbrePrograma $p
  if ($p -eq 'vp3556ex') {
    # tabelas de preços: sem número o vpprod4 sai vazio. 1 = CUSTO, 2 e 3 = venda (como o usuário roda à mão)
    Start-Sleep 1; Ativa $j | Out-Null
    foreach ($t in '1','2','3') { $ws.SendKeys("{HOME}+{END}$t{TAB}"); Start-Sleep -Milliseconds 300 }
    Log '  vp3556ex: tabelas 1, 2 e 3'
  }
  ApertaF9 $j
  $z = EsperaZip $p $ini -AjudaF9
  Log ("OK  {0}  {1:N0} bytes  {2}s" -f $z.Name, $z.Length, [int]((Get-Date) - $ini).TotalSeconds)
}
function GeraRelatorio($p) {
  # relatório (não exportação): F9 nas telas, o Audience grava <empresa>_..._<programa>_<data>.html em C:\Audience\arq
  $ini = Get-Date; $script:progAtual = $p; $script:mapaN = 0
  $j = AbrePrograma $p
  ApertaF9 $j
  $z = EsperaZip $p $ini -AjudaF9 -Ext 'html'
  FechaViewer
  Log ("OK  {0}  {1:N0} bytes  {2}s" -f $z.Name, $z.Length, [int]((Get-Date) - $ini).TotalSeconds)
}
function Passo($titulo, $teclas, $espera) {
  # espera a janela aparecer (até 15 s) e ativa pelo título completo
  $j = $null; for ($k = 0; $k -lt 15 -and -not $j; $k++) { $j = Achar "$titulo*"; if (-not $j) { Start-Sleep 1 } }
  if (-not $j -or -not (Ativa $j)) { Print 'vp4254ex'; throw "Não achei a janela '$titulo'." }
  $ws.SendKeys($teclas); Start-Sleep -Milliseconds $espera
}
function GeraComissoes($opcao) {
  # vp4254ex — passos do roteiro_relatorios.md (01 = títulos normais -> vp42541a; 02 = antecipações -> vp42541b)
  $ini = Get-Date
  $j = AbrePrograma 'vp4254ex'
  Start-Sleep 2; Ativa $j | Out-Null   # a lista 01/02 demora um pouco para aceitar tecla
  $tipo = '{HOME}'; if ($opcao -eq 2) { $tipo += '{DOWN}' }
  $ws.SendKeys($tipo); Start-Sleep -Milliseconds 600; ApertaF9 $j
  for ($k = 0; $k -lt 10 -and -not (Achar 'vpsel*'); $k++) { Start-Sleep 1 }
  if (-not (Achar 'vpsel*') -and (Achar 'vp4254ex*')) { Log '  vp4254ex: F9 de novo'; ApertaF9 (Achar 'vp4254ex*'); Start-Sleep 3 }
  Passo 'vpsel' '{HOME}' 300;    $ws.SendKeys('{DOWN}'); Start-Sleep -Milliseconds 300; $ws.SendKeys('{ENTER}'); Start-Sleep 2
  $ws.SendKeys('{F5}'); Start-Sleep 1; $ws.SendKeys('{F9}'); Start-Sleep 2
  Passo 'vpsel' '{F9}' 3000
  Passo 'vpdatas' $inicioAno 500; $ws.SendKeys('{F9}'); Start-Sleep 3   # final fica 31/12/2076 = até hoje
  Passo 'vp4254 - Listagem' '{F9}' 2000
  $z = EsperaZip 'vp4254ex' $ini
  Log ("OK  vp4254ex opção 0{0}  {1}  {2}s" -f $opcao, $z.Name, [int]((Get-Date) - $ini).TotalSeconds)
  return $z
}
function Copia {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $hoje = (Get-Date).Date
  $zips = @{}
  foreach ($p in (@($mapa.Values) + $simples | Select-Object -Unique)) {
    $z = Get-ChildItem $arq -Filter "$($emp)_*_$($p)_*.zip" | Sort-Object LastWriteTime | Select-Object -Last 1
    if ($z) { $zips[$p] = $z; if ($z.LastWriteTime -lt $hoje) { Log "ATENÇÃO: $p mais recente é de $($z.LastWriteTime)" } }
  }
  foreach ($nome in $mapa.Keys) {
    $p = $mapa[$nome]; if (-not $zips[$p]) { Log "FALTOU zip do $p para $nome"; continue }
    $zip = [IO.Compression.ZipFile]::OpenRead($zips[$p].FullName)
    $e = $zip.Entries | Where-Object { $_.Name -eq $nome }
    if ($e) { $alvo = Join-Path $destino $nome; [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $alvo, $true); (Get-Item $alvo).LastWriteTime = $zips[$p].LastWriteTime; Log "copiado $nome <- $($zips[$p].Name)" }
    else { Log "FALTOU $nome dentro de $($zips[$p].Name)" }
    $zip.Dispose()
  }
  # zip completo de cada programa (materiais, estoques, preços...) fica em EXTRAS\<programa>, fora da pasta do app
  foreach ($p in $zips.Keys) {
    $d = Join-Path $extras $p; Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive $zips[$p].FullName $d -Force
  }
  Log "EXTRAS atualizado: $(($zips.Keys | Sort-Object) -join ', ')"
}
# ---------- foto do fechamento (estoques) ----------
# O 3577 (produto acabado) e o 3353 (matérias-primas) só dão o estoque DO DIA em que rodam.
# Na 1ª rodada de cada mês (de preferência no dia 1º) o robô roda também o vp3577ex e o vp3556ex (preços/custos)
# e o vp3752 (OFs em processo nas oficinas, com valorização) e guarda uma cópia fixa em
# C:\PINKPOA\FOTOS\fechamento_AAAA-MM (AAAA-MM = mês que fechou).
$fotos   = 'C:\PINKPOA\FOTOS'
$mesFech = (Get-Date).AddMonths(-1).ToString('yyyy-MM')
$dirFoto = Join-Path $fotos "fechamento_$mesFech"
$fotoArq = 'vp3577ex.csv','vpmate1.csv','vpmate2.csv','vpmate3.csv','vpmate6.csv','vpprod1.csv','vpprod4.csv'
function FotoMes {
  if (Test-Path (Join-Path $dirFoto 'vp3577ex.csv')) { return }
  $hoje = (Get-Date).Date; $falta = @()
  foreach ($n in $fotoArq) { $f = Join-Path $destino $n; if (-not (Test-Path $f) -or (Get-Item $f).LastWriteTime -lt $hoje) { $falta += $n } }
  if ($falta -contains 'vp3577ex.csv' -or $falta -contains 'vpmate3.csv') { Log "FOTO do fechamento $mesFech NÃO tirada (arquivo de hoje faltando: $($falta -join ', ')) — tenta na próxima rodada"; return }
  New-Item -ItemType Directory -Force $dirFoto | Out-Null
  foreach ($n in $fotoArq) { $f = Join-Path $destino $n; if (Test-Path $f) { Copy-Item $f (Join-Path $dirFoto $n) -Force } }
  $emProc = ''
  $h3752 = Get-ChildItem $arq -Filter "$($emp)_*_vp3752_*.html" -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge $hoje } | Sort-Object LastWriteTime | Select-Object -Last 1
  if ($h3752) {
    Copy-Item $h3752.FullName (Join-Path $dirFoto 'vp3752.html') -Force
    $t = ([IO.File]::ReadAllText($h3752.FullName, [Text.Encoding]::GetEncoding(1252)) -replace '<[^>]+>', ' ' -replace '&nbsp;', ' ' -replace '\s+', ' ')
    if ($t -match 'Totais gerais\s+([\d\.\s]+?)\s+([\d\.]+,\d{2})') { $emProc = "Em processo (vp3752, peças nas oficinas): R$ $($matches[2])`r`n" }
    else { $emProc = "Em processo: vp3752.html guardado (total não lido — abrir o arquivo)`r`n" }
  } else { $falta += 'vp3752 (html)' }
  $txt = "Foto do estoque para o fechamento de $mesFech`r`nTirada em $(Get-Date -Format 'dd/MM/yyyy HH:mm') (posição do Audience nesse momento).`r`n" +
         "vp3577ex = produto acabado (região Estoques/Reservas x preço de custo) · vpmate* = matérias-primas (vp3353ex) · vpprod* = produtos e preços (vp3556ex) · vp3752.html = OFs em processo nas oficinas`r`n" + $emProc +
         $(if ($falta.Count) { "Sem arquivo do dia: $($falta -join ', ')`r`n" } else { '' })
  [IO.File]::WriteAllText((Join-Path $dirFoto 'LEIA.txt'), $txt, [Text.Encoding]::UTF8)
  Log "FOTO do fechamento $mesFech guardada em $dirFoto"
}
function CopiaComissoes($a, $b) {
  # mesmo padrão do copiar_comissoes.ps1: vp42541a/b_<mês anterior>.csv
  $comp = (Get-Date).AddMonths(-1).ToString('yyyy-MM')
  $par = @($a, $b); $nomes = 'vp42541a', 'vp42541b'
  for ($i = 0; $i -lt 2; $i++) {
    $tmp = Join-Path $env:TEMP ('pk_' + $nomes[$i]); Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive $par[$i].FullName $tmp -Force
    $csvs = @(Get-ChildItem $tmp -File -Recurse -Filter *.csv | Where-Object Name -ne 'vp.csv'); $n = 0
    foreach ($c in $csvs) {
      $n++; $suf = if ($csvs.Count -gt 1) { "_$n" } else { '' }
      $novo = Join-Path $destino ('{0}_{1}{2}.csv' -f $nomes[$i], $comp, $suf)
      Copy-Item $c.FullName $novo -Force; (Get-Item $novo).LastWriteTime = $par[$i].LastWriteTime; Log "copiado $novo"
    }
    Remove-Item $tmp -Recurse -Force
  }
}

# ---------- execução ----------
$erros = 0; $falhou = @()
try {
  Log '===== início'
  & 'C:\PINKPOA\login_audience.ps1'   # entra se estiver fechado; aberto, só responde avisos vpsegu (ex.: interromper sessão presa)
  if (-not (Achar 'VerUP*')) { throw 'Não consegui entrar no Audience.' }
  # com powershell -File a lista chega como um texto só ("vp4151ex,vp4251ex"): separa por vírgula/espaço
  if ($Somente) { $Somente = @($Somente -split '[,; ]+' | Where-Object { $_ }) }
  $lista = if ($Somente) { $Somente } elseif ($Completo) { $simples + 'vp4254ex' } else { $diario }
  # 1ª rodada do mês: entra o produto acabado e os preços para a foto do fechamento
  if (-not $Somente -and -not $Completo -and -not (Test-Path (Join-Path $dirFoto 'vp3577ex.csv'))) { $lista = @($lista) + 'vp3577ex','vp3556ex','vp3752' | Select-Object -Unique; Log "1ª rodada de $((Get-Date).ToString('MM/yyyy')): inclui vp3577ex, vp3556ex e vp3752 para a foto do fechamento $mesFech" }
  Log "programas: $($lista -join ', ')"
  foreach ($p in $lista) {
    try {
      if ($p -eq 'vp4254ex') { $a = GeraComissoes 1; $b = GeraComissoes 2; CopiaComissoes $a $b }
      elseif ($p -eq 'vp3752') { GeraRelatorio $p }
      else { GeraSimples $p }
    } catch {
      $erros++; $falhou += $p; Log "ERRO $p : $($_.Exception.Message)"
      # espera a tela de andamento de outro programa acabar (até 15 min) e fecha as telas paradas (com F9=Ok)
      for ($k = 0; $k -lt 180 -and (Titulos | Where-Object { $_ -like 'vp*' -and $_ -notlike 'VerUP*' -and -not (TemF9 $_) }); $k++) { Start-Sleep 5 }
      try { LimpaTelas } catch { Log "ERRO: $($_.Exception.Message)" }
    }
  }
  # nenhum fica de fora: quem falhou ganha mais 2 chances no fim, com as telas paradas fechadas antes
  for ($volta = 2; $volta -le 3 -and $falhou.Count; $volta++) {
    $agora = @($falhou); $falhou = @()
    foreach ($p in $agora) {
      try {
        GaranteAudience
        Log "tentando de novo ($volta.ª vez): $p"
        if ($p -eq 'vp4254ex') { $a = GeraComissoes 1; $b = GeraComissoes 2; CopiaComissoes $a $b }
        elseif ($p -eq 'vp3752') { GeraRelatorio $p }
        else { GeraSimples $p }
        $erros--; Log "OK na $volta.ª tentativa: $p"
      } catch {
        $falhou += $p; Log "ERRO de novo $p : $($_.Exception.Message)"
        for ($k = 0; $k -lt 180 -and (Titulos | Where-Object { $_ -like 'vp*' -and $_ -notlike 'VerUP*' -and -not (TemF9 $_) }); $k++) { Start-Sleep 5 }
        try { LimpaTelas } catch { Log "ERRO: $($_.Exception.Message)" }
      }
    }
  }
  if ($falhou.Count) { Log "FICOU DE FORA (3 tentativas): $($falhou -join ', ')" }
  FechaViewer
  Copia
  try { FotoMes } catch { Log "ERRO na foto do fechamento: $($_.Exception.Message)" }
  # aciona o PinkPoa: o app (v2.14.375+) com #importar varre a pasta conectada (C:\PINKPOA\EXPORT) e importa o que for novo
  if (-not $Somente -or $Importar) {
    Start-Process 'https://www.pinkpoafinanceiro.com.br/#importar'
    Log 'PinkPoa aberto com #importar (a importação roda no navegador em ~1 min; precisa estar logado e com a pasta conectada)'
  }
  Log "===== fim ($erros erro(s))"
} catch {
  Log "ERRO GERAL: $($_.Exception.Message)"; Print 'geral'; exit 1
}
if ($erros) { exit 2 }
