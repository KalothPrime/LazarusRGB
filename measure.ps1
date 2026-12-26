$exe = 'C:\AI Projects\LazarusRGB\bin\LazarusRGB.exe'
"exe bytes: " + (Get-Item $exe).Length
Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine=('"' + $exe + '"')} | Out-Null
Start-Sleep 5
$p = Get-Process LazarusRGB -ErrorAction SilentlyContinue
if ($p) {
  "RAM working set: " + [math]::Round($p.WorkingSet64/1MB,1) + " MB"
  "RAM private:     " + [math]::Round($p.PrivateMemorySize64/1MB,1) + " MB"
  Stop-Process -Id $p.Id
} else { "process not found" }
