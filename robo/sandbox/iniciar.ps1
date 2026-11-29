# Roda DENTRO do Windows Sandbox, ao entrar: copia o Audience, abre o programa e liga o ajudante (agente.ps1).
$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force C:\ponte\cmd, C:\ponte\res | Out-Null
"$(Get-Date -Format s) iniciando" | Out-File C:\ponte\res\_log.txt -Encoding utf8
robocopy C:\AudienceHost C:\Audience /E /NFL /NDL /NJH /NJS /XD arq "Copia de arquivos" | Out-Null
New-Item -ItemType Directory -Force C:\Audience\arq | Out-Null
"$(Get-Date -Format s) Audience copiado" | Out-File C:\ponte\res\_log.txt -Append -Encoding utf8
Start-Process -FilePath C:\Audience\sp2tccli.exe -WorkingDirectory C:\Audience
"$(Get-Date -Format s) Audience aberto - aguardando o login do usuario" | Out-File C:\ponte\res\_log.txt -Append -Encoding utf8
Start-Process powershell.exe -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File','C:\ponte\agente.ps1' -WindowStyle Hidden
