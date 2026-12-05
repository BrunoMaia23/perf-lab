# Ported from a private working copy, not re-run after porting. (gpu_sampler.ps1; only this header changed, see docs/PORTING.md)
# Samples the graphics card every -Seconds (read only, through nvidia-smi) while a test runs.
# One line per sample in -Out (CSV). Ends when the file "<Out>.stop" exists or after -MaxMinutes.
#   gpu_sampler.ps1 -Out <folder>\x_gpu.csv [-Seconds 5] [-MaxMinutes 50]
param([Parameter(Mandatory = $true)][string]$Out, [int]$Seconds = 5, [int]$MaxMinutes = 50)
[System.Diagnostics.Process]::GetCurrentProcess().PriorityClass = 'BelowNormal'
$smi = "C:\Windows\System32\nvidia-smi.exe"
Remove-Item -LiteralPath "$Out.stop" -Force -ErrorAction SilentlyContinue
Set-Content -LiteralPath $Out -Encoding ascii -Value "time,temp_c,power_w,clock_gr_mhz,clock_mem_mhz,util_pct,fan_pct,mem_used_mb"
$end = (Get-Date).AddMinutes($MaxMinutes)
while ((Get-Date) -lt $end -and -not (Test-Path -LiteralPath "$Out.stop")) {
    $l = ((& $smi --query-gpu=temperature.gpu,power.draw,clocks.gr,clocks.mem,utilization.gpu,fan.speed,memory.used --format=csv,noheader,nounits) -replace '\s', '')
    Add-Content -LiteralPath $Out -Encoding ascii -Value ("{0:HH:mm:ss},{1}" -f (Get-Date), $l)
    Start-Sleep -Seconds $Seconds
}
Remove-Item -LiteralPath "$Out.stop" -Force -ErrorAction SilentlyContinue
