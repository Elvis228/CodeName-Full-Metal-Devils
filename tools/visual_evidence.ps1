[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Godot,
    [string] $Project = 'game',
    [Parameter(Mandatory)] [string] $Output,
    [ValidateSet('Capture', 'Benchmark')] [string[]] $Stage = @('Capture', 'Benchmark'),
    [string] $Shots = 'all',
    [ValidateSet('quality', 'performance')] [string] $Profile = 'quality',
    [ValidateSet('all', 'street_cafe')] [string] $BenchmarkSegment = 'all',
    [ValidateRange(10, 300)] [int] $Seconds = 75,
    [ValidateRange(1, 5)] [int] $Runs = 2
)

$ErrorActionPreference = 'Stop'
$engine = (Resolve-Path -LiteralPath $Godot).Path
$projectPath = (Resolve-Path -LiteralPath $Project).Path
$out = (New-Item -ItemType Directory -Force $Output).FullName
$logs = (New-Item -ItemType Directory -Force (Join-Path $out 'logs')).FullName
$phase = Split-Path -Leaf $out
$toolDirectory = Join-Path $PSScriptRoot '../.tools/visual-userdata'
$appData = $env:APPDATA
$env:APPDATA = (New-Item -ItemType Directory -Force (Join-Path $toolDirectory $phase)).FullName
$common = @('--path', $projectPath, '--rendering-method', 'forward_plus', '--rendering-driver', 'vulkan',
    '--fullscreen', '--resolution', '1920x1080', '--disable-vsync', '--audio-driver', 'Dummy')
$userArgs = @("--artifact-dir=$out", "--build-id=visual_overhaul_v1-$phase", '--seed=2207', "--profile=$Profile")

function Invoke-Evidence([string] $Log, [string[]] $ModeArgs) {
    & $engine @common --log-file (Join-Path $logs $Log) -- @ModeArgs @userArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Godot exited with code $LASTEXITCODE. See $Log."
    }
}

try {
    if ($Stage -contains 'Capture') {
        $selector = if ($Shots -eq 'all') { '--capture-suite' } else { "--capture-suite=$Shots" }
        Invoke-Evidence 'capture_1080p.log' @($selector)
        $manifest = Get-Content (Join-Path $out 'capture_manifest.json') -Raw | ConvertFrom-Json
        if (!$manifest.captures -or ($manifest.captures | Where-Object { $_.width -ne 1920 -or $_.height -ne 1080 })) {
            throw 'The capture suite did not produce a 1920x1080 framebuffer. Check display mode and capture manifest.'
        }
    }

    if ($Stage -contains 'Benchmark') {
        $bench = (New-Item -ItemType Directory -Force (Join-Path $out 'benchmarks')).FullName
        $processName = [System.IO.Path]::GetFileNameWithoutExtension($engine) -replace '_console$', ''
        $segmentArgs = @()
        $tagPrefix = "${Profile}_1080p"
        if ($BenchmarkSegment -ne 'all') {
            $segmentArgs = @("--benchmark-segment=$BenchmarkSegment")
            $tagPrefix = "${tagPrefix}_$BenchmarkSegment"
        }
        for ($run = 1; $run -le $Runs; $run++) {
            $tag = "${tagPrefix}_run$run"
            $csv = Join-Path $bench "${tag}_system.csv"
            $meter = Start-Job -ArgumentList $csv, $processName -ScriptBlock {
                param($outputCsv, $name)
                $nvidia = Get-Command nvidia-smi -ErrorAction SilentlyContinue
                $culture = [Globalization.CultureInfo]::InvariantCulture
                'utc,gpu_percent,device_vram_mib,godot_working_set_mib,godot_private_mib' | Set-Content $outputCsv
                while ($true) {
                    $proc = Get-Process -Name $name -ErrorAction SilentlyContinue | Sort-Object StartTime -Descending | Select-Object -First 1
                    if ($proc) {
                        $gpu = ','
                        if ($nvidia) {
                            $gpu = & $nvidia.Source --query-gpu=utilization.gpu,memory.used --format=csv,noheader,nounits | Select-Object -First 1
                        }
                        $rss = ($proc.WorkingSet64 / 1MB).ToString('F1', $culture)
                        $private = ($proc.PrivateMemorySize64 / 1MB).ToString('F1', $culture)
                        $utc = (Get-Date).ToUniversalTime().ToString('o')
                        "$utc,$gpu,$rss,$private" | Add-Content $outputCsv
                    }
                    Start-Sleep -Milliseconds 800
                }
            }
            try {
                Invoke-Evidence "benchmark_$tag.log" (@('--benchmark', "--benchmark-seconds=$Seconds",
                    "--bench-tag=$tag", '--bench-run-kind=post_capture_warm') + $segmentArgs)
                $summary = Get-Content (Join-Path $bench "${tag}_summary.json") -Raw | ConvertFrom-Json
                if ($summary.renderer.window[0] -ne 1920 -or $summary.renderer.window[1] -ne 1080) {
                    throw "The benchmark did not run at 1920x1080. See ${tag}_summary.json."
                }
            } finally {
                Stop-Job $meter
                Receive-Job $meter
                Remove-Job $meter
            }
        }
    }
} finally {
    $env:APPDATA = $appData
}
