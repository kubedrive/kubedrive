$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
$tree = [Windows.Automation.TreeScope]::Descendants
$any = [Windows.Automation.Condition]::TrueCondition
function Find-Element([string]$name) {
  $deadline = (Get-Date).AddSeconds(25)
  do {
    $process = Get-Process kubedrive -ErrorAction SilentlyContinue | Where-Object MainWindowHandle -ne 0 | Select-Object -First 1
    if ($process) {
      try {
        $window = [Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)
        $elements = $window.FindAll($tree, $any)
        foreach ($e in $elements) { if ($e.Current.Name -like $name) { return $e } }
      } catch [Windows.Automation.ElementNotAvailableException] {}
    }
    Start-Sleep -Milliseconds 400
  } while ((Get-Date) -lt $deadline)
  $names = @($elements | ForEach-Object { $_.Current.Name } | Where-Object { $_ } | Select-Object -Last 30)
  throw "Missing '$name'. Visible elements: $($names -join ' | ')"
}
function Click-Element([string]$name) {
  $element = Find-Element $name
  foreach ($p in @([Windows.Automation.InvokePattern]::Pattern,[Windows.Automation.SelectionItemPattern]::Pattern,[Windows.Automation.TogglePattern]::Pattern)) {
    $object = $null
    if ($element.TryGetCurrentPattern($p,[ref]$object)) {
      if ($p -eq [Windows.Automation.InvokePattern]::Pattern) {$object.Invoke()}
      elseif ($p -eq [Windows.Automation.SelectionItemPattern]::Pattern) {$object.Select()}
      else {$object.Toggle()}
      return
    }
  }
  $element.SetFocus()
  $shell = New-Object -ComObject WScript.Shell
  $shell.SendKeys('{ENTER}')
}
$pkg = Get-AppxPackage AKStudio.KubeDrive
$id = @((Get-AppxPackageManifest $pkg).Package.Applications.Application)[0].Id
function Restart-App {
  Get-Process kubedrive -ErrorAction SilentlyContinue | Stop-Process
  Start-Sleep 1
  Start-Process explorer.exe "shell:AppsFolder\$($pkg.PackageFamilyName)!$id"
}
$null = Find-Element 'No contexts found in kubeconfig*'
Write-Output 'Confirmed clean empty state'
$ready = Join-Path $env:RUNNER_TEMP 'store-fixture-ports.json'
$errlog = Join-Path $env:RUNNER_TEMP 'fixture-stderr.txt'
$python = (Get-Command python.exe).Source
$fixture = Start-Process -FilePath $python -ArgumentList @((Resolve-Path 'qa/store-api.py'),$ready) -RedirectStandardError $errlog -PassThru
try {
  for ($attempt=0; $attempt -lt 50 -and !(Test-Path $ready); $attempt++) {
    if ($fixture.HasExited) { throw "Fixture exited: $(Get-Content $errlog -Raw)" }
    Start-Sleep -Milliseconds 200
  }
  $ports = Get-Content $ready -Raw | ConvertFrom-Json
  foreach ($port in $ports) { $version = Invoke-RestMethod -NoProxy "http://127.0.0.1:$port/version"; Write-Output "$port $($version.gitVersion)" }
  $empty = @{apiVersion='v1';kind='Config';users=@(@{name='demo';user=@{}});clusters=@();contexts=@()}
  foreach ($i in 1..4) {
    $n = "tutorial-$i"
    $empty.clusters += @{name=$n;cluster=@{server="http://127.0.0.1:$($ports[$i-1])"}}
    $empty.contexts += @{name=$n;context=@{cluster=$n;user='demo'}}
  }
  New-Item -Type Directory "$HOME/.kube" -Force | Out-Null
  $empty | ConvertTo-Json -Depth 8 | Set-Content "$HOME/.kube/config" -Encoding utf8
  Restart-App
  foreach ($i in 1..3) {
    Click-Element "Open tutorial-$i"
    Click-Element 'Use this cluster'
    $null = Find-Element "tutorial-${i}: Connected*"
    Write-Output "Opened tutorial-$i overview"
    Click-Element 'All clusters'
  }
  Click-Element 'Open tutorial-4'
  $null = Find-Element 'Replace from*'
  Restart-App
  $null = Find-Element 'Replace from*'
  Write-Output 'Fourth cluster still blocked after restart'
  Click-Element 'All clusters'
  Click-Element 'Open tutorial-1'
  Click-Element '*Critical Pod shop/inventory*'
  Click-Element 'Logs'
  $null = Find-Element '*starting inventory*'
  Click-Element 'Log of the previous run*'
  $null = Find-Element '*FATAL lookup inventory-db.shop*'
  Write-Output 'Confirmed previous-container log via the Store app'
} finally { Stop-Process -Id $fixture.Id -ErrorAction SilentlyContinue }
