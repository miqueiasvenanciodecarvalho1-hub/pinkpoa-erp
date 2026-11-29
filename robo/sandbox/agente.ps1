# Ajudante que roda DENTRO do Windows Sandbox: lê pedidos em C:\ponte\cmd\*.json e executa no Sandbox
# (captura de tela, clique, digitar texto, teclas, listar janelas). Nada aqui toca a área de trabalho do usuário.
# Pedido: {"acao":"tela"} | {"acao":"clique","x":100,"y":200} | {"acao":"duplo","x":..,"y":..}
#         {"acao":"digitar","texto":"vp1252ex"} | {"acao":"teclas","teclas":"{ENTER}"} | {"acao":"janelas"} | {"acao":"focar","titulo":"VerUP"}
# Resposta: C:\ponte\res\<nome>.txt (e <nome>.png quando há captura).
# Senhas NUNCA passam por aqui: o login do Audience é digitado pelo usuário na janela do Sandbox.
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Text;
public class W {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(int f, int x, int y, int d, int e);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  public delegate bool EP(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EP f, IntPtr l);
  [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
}
"@
[W]::SetProcessDPIAware() | Out-Null
$wsh = New-Object -ComObject WScript.Shell
function Janelas { $l = New-Object System.Collections.ArrayList
  [W]::EnumWindows({ param($h,$p) if([W]::IsWindowVisible($h)){ $sb=New-Object System.Text.StringBuilder 256; [W]::GetWindowText($h,$sb,256)|Out-Null; if($sb.Length){ [void]$l.Add(@{h=$h;t=$sb.ToString()}) } }; $true }, [IntPtr]::Zero) | Out-Null; $l }
function Tela($arq) { $b=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $bmp=New-Object System.Drawing.Bitmap $b.Width,$b.Height
  $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Location,[System.Drawing.Point]::Empty,$b.Size); $bmp.Save($arq,[System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose(); "$($b.Width)x$($b.Height)" }
"$(Get-Date -Format s) ajudante ligado" | Out-File C:\ponte\res\_log.txt -Append -Encoding utf8
while ($true) {
  foreach ($f in (Get-ChildItem C:\ponte\cmd -Filter *.json -ErrorAction SilentlyContinue | Sort-Object Name)) {
    $nome = $f.BaseName; $out = "C:\ponte\res\$nome.txt"
    try {
      $c = Get-Content $f.FullName -Raw | ConvertFrom-Json; Remove-Item $f.FullName -Force
      switch ($c.acao) {
        'tela'    { $r = Tela "C:\ponte\res\$nome.png"; "ok tela $r" | Out-File $out -Encoding utf8 }
        'clique'  { [W]::SetCursorPos([int]$c.x,[int]$c.y)|Out-Null; Start-Sleep -Milliseconds 120; [W]::mouse_event(2,0,0,0,0); [W]::mouse_event(4,0,0,0,0); "ok" | Out-File $out -Encoding utf8 }
        'duplo'   { [W]::SetCursorPos([int]$c.x,[int]$c.y)|Out-Null; Start-Sleep -Milliseconds 120; 1..2|%{ [W]::mouse_event(2,0,0,0,0); [W]::mouse_event(4,0,0,0,0); Start-Sleep -Milliseconds 80 }; "ok" | Out-File $out -Encoding utf8 }
        'digitar' { $t = ([string]$c.texto) -replace '([+^%~(){}\[\]])','{$1}'; $wsh.SendKeys($t); "ok" | Out-File $out -Encoding utf8 }
        'teclas'  { $wsh.SendKeys([string]$c.teclas); "ok" | Out-File $out -Encoding utf8 }
        'janelas' { (Janelas | ForEach-Object { $_.t }) -join "`r`n" | Out-File $out -Encoding utf8 }
        'focar'   { $j = Janelas | Where-Object { $_.t -like "*$($c.titulo)*" } | Select-Object -First 1
                    $m = if ($j) { [W]::ShowWindow($j.h,3)|Out-Null; [W]::SetForegroundWindow($j.h)|Out-Null; "ok $($j.t)" } else { "sem janela" }; $m | Out-File $out -Encoding utf8 }
        default   { "acao desconhecida: $($c.acao)" | Out-File $out -Encoding utf8 }
      }
      if ($c.depois -and $c.acao -ne 'tela') { Start-Sleep -Milliseconds ([int]$c.depois); Tela "C:\ponte\res\$nome.png" | Out-Null }
    } catch { "erro: $($_.Exception.Message)" | Out-File $out -Encoding utf8 }
  }
  Start-Sleep -Milliseconds 400
}
