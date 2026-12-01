# PinkPoa — rodar o robô do Audience AGORA, quando você não estiver usando o computador.
# Atalhos na Área de Trabalho (criados por: powershell -ExecutionPolicy Bypass -File C:\PINKPOA\rodar_agora.ps1 -CriarAtalhos):
#   "PinkPoa · Rodar robô (rotina do dia)"  -> faturamento, contas a receber, comissões e matérias-primas
#   "PinkPoa · Rodar robô (completo)"       -> todos os programas (inclui vp3577ex de peças/estoque; mais demorado)
# Usa C:\PINKPOA\robo.conf e C:\PINKPOA\audience.cred (criados pelo instalar_robo.ps1). A senha não passa por aqui.
param([switch]$Completo, [switch]$CriarAtalhos)
$pasta = 'C:\PINKPOA'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

if ($CriarAtalhos) {
  $ws = New-Object -ComObject WScript.Shell; $desk = [Environment]::GetFolderPath('Desktop')
  foreach ($a in @(@{n='PinkPoa · Rodar robô (rotina do dia)'; arg=''}, @{n='PinkPoa · Rodar robô (completo)'; arg=' -Completo'})) {
    $l = $ws.CreateShortcut((Join-Path $desk ($a.n + '.lnk')))
    $l.TargetPath = 'powershell.exe'
    $l.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File `"$pasta\rodar_agora.ps1`"" + $a.arg
    $l.WorkingDirectory = $pasta; $l.IconLocation = 'C:\Audience\sp2tccli.exe,0'
    $l.Description = 'Roda o robô do Audience agora (use quando não estiver mexendo no computador)'; $l.Save()
  }
  Write-Host 'Atalhos criados na Área de Trabalho.'; return
}

foreach ($f in 'gerar_tudo.ps1', 'login_audience.ps1', 'robo.conf', 'audience.cred') {
  if (-not (Test-Path (Join-Path $pasta $f))) { [System.Windows.Forms.MessageBox]::Show("Falta $pasta\$f. Rode o instalar_robo.ps1 primeiro.", 'PinkPoa · robô', 'OK', 'Error') | Out-Null; return }
}

# aviso com 15 s para cancelar
$tipo = if ($Completo) { 'COMPLETO (todos os programas, ~40 min)' } else { 'ROTINA DO DIA (~20 min)' }
$f = New-Object System.Windows.Forms.Form
$f.Text = 'PinkPoa · robô do Audience'; $f.Size = New-Object System.Drawing.Size(520, 230); $f.StartPosition = 'CenterScreen'; $f.TopMost = $true; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false
$lb = New-Object System.Windows.Forms.Label; $lb.Location = '18,15'; $lb.Size = '480,110'; $lb.Font = New-Object System.Drawing.Font('Segoe UI', 10)
$f.Controls.Add($lb)
$bc = New-Object System.Windows.Forms.Button; $bc.Text = 'Cancelar'; $bc.Location = '280,140'; $bc.Size = '100,32'; $bc.DialogResult = 'Cancel'; $f.Controls.Add($bc); $f.CancelButton = $bc
$bo = New-Object System.Windows.Forms.Button; $bo.Text = 'Começar já'; $bo.Location = '390,140'; $bo.Size = '100,32'; $bo.DialogResult = 'OK'; $f.Controls.Add($bo)
$script:seg = 15
$t = New-Object System.Windows.Forms.Timer; $t.Interval = 1000
$atual = { $lb.Text = "O robô vai rodar a $tipo.`n`nEle usa o MOUSE e o TECLADO deste computador: não mexa até aparecer o aviso de 'Pronto'.`n`nComeça em $($script:seg) s — para não rodar agora, clique em Cancelar." }
& $atual
$t.Add_Tick({ $script:seg--; & $atual; if ($script:seg -le 0) { $t.Stop(); $f.DialogResult = 'OK'; $f.Close() } })
$t.Start(); $r = $f.ShowDialog(); $t.Stop()
if ($r -ne 'OK') { return }

$ini = Get-Date
$log = Join-Path $pasta ('logs\' + (Get-Date -Format 'yyyy-MM-dd') + '.log')
try {
  if ($Completo) { & (Join-Path $pasta 'gerar_tudo.ps1') -Completo } else { & (Join-Path $pasta 'gerar_tudo.ps1') }
  $ok = $true; $msg = "Pronto em $([int]((Get-Date) - $ini).TotalMinutes) min. Os arquivos estão em $pasta\EXPORT e o PinkPoa foi aberto para importar.`n`nJá pode usar o computador."
} catch {
  $ok = $false; $msg = "O robô parou com erro: $($_.Exception.Message)`n`nVeja o log e os prints em $pasta\logs.`nJá pode usar o computador."
}
[System.Windows.Forms.MessageBox]::Show($msg, 'PinkPoa · robô do Audience', 'OK', $(if ($ok) { 'Information' } else { 'Warning' })) | Out-Null
