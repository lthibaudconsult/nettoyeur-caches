# Nettoyeur - outil de nettoyage gratuit pour Windows (fichiers temporaires, caches, corbeille).
# 1. "Analyser" mesure ce que chaque element occupe, sans rien toucher.
# 2. "Nettoyer" ne supprime que ce qui est coche, apres confirmation.
# Les fichiers en cours d'utilisation sont ignores, et les liens (jonctions) ne sont jamais suivis.
# Les elements "admin" ne sont accessibles qu'en relancant l'outil en administrateur.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$L = $env:LOCALAPPDATA; $R = $env:APPDATA
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

function Get-Chromium($root) { @("$root\*\Cache", "$root\*\Code Cache", "$root\*\GPUCache") }

# N = nom, P = dossiers dont le CONTENU est vide, F = fichiers precis, On = coche par defaut,
# Proc = processus a fermer pour un nettoyage complet, Admin = demande les droits administrateur.
$cats = @(
    @{ N = 'Fichiers temporaires Windows'; P = @($env:TEMP); On = $true }
    @{ N = 'Corbeille'; Special = 'recycle'; On = $true }
    @{ N = 'Cache Brave'; P = Get-Chromium "$L\BraveSoftware\Brave-Browser\User Data"; On = $true; Proc = 'brave' }
    @{ N = 'Cache Opera'; P = @("$L\Opera Software\Opera Stable\Cache", "$L\Opera Software\Opera Stable\Default\Cache",
            "$R\Opera Software\Opera Stable\Code Cache", "$R\Opera Software\Opera Stable\GPUCache",
            "$R\Opera Software\Opera Stable\Default\Code Cache", "$R\Opera Software\Opera Stable\Default\GPUCache"); On = $true; Proc = 'opera' }
    @{ N = 'Cache Chrome'; P = Get-Chromium "$L\Google\Chrome\User Data"; On = $true; Proc = 'chrome' }
    @{ N = 'Cache Edge'; P = Get-Chromium "$L\Microsoft\Edge\User Data"; On = $true; Proc = 'msedge' }
    @{ N = 'Cache Discord'; P = @("$R\discord\Cache", "$R\discord\Code Cache", "$R\discord\GPUCache"); On = $true; Proc = 'Discord' }
    @{ N = "Rapports d'erreurs et dumps"; P = @("$L\CrashDumps", "$L\Microsoft\Windows\WER\ReportArchive", "$L\Microsoft\Windows\WER\ReportQueue"); On = $true }
    @{ N = 'Cache des miniatures'; F = @("$L\Microsoft\Windows\Explorer\thumbcache_*.db", "$L\Microsoft\Windows\Explorer\iconcache_*.db"); On = $false
        Note = "Se reconstruit ; ceux ouverts par l'Explorateur sont ignorés" }
    @{ N = 'Cache de shaders (DirectX, NVIDIA)'; P = @("$L\D3DSCache", "$L\NVIDIA\DXCache", "$L\NVIDIA\GLCache"); On = $false
        Note = 'Les jeux saccadent un moment le temps de les recompiler' }
    @{ N = 'Temp système (C:\Windows\Temp)'; P = @("$env:SystemRoot\Temp"); On = $true; Admin = $true }
    @{ N = 'Téléchargements de Windows Update'; P = @("$env:SystemRoot\SoftwareDistribution\Download"); On = $false; Admin = $true
        Note = 'Fichiers déjà installés ; Windows les retélécharge si besoin' }
)

# ---------- moteur ----------
function Get-Targets($c) {
    $t = New-Object System.Collections.Generic.List[System.IO.FileSystemInfo]
    foreach ($p in @($c.P)) { if (-not $p) { continue }
        foreach ($d in (Get-Item -Path $p -Force -EA SilentlyContinue)) {
            if ($d -is [IO.DirectoryInfo] -and -not ($d.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                try { foreach ($i in $d.EnumerateFileSystemInfos()) { $t.Add($i) } } catch {} } } }
    foreach ($p in @($c.F)) { if (-not $p) { continue }
        foreach ($f in (Get-Item -Path $p -Force -EA SilentlyContinue)) { if ($f -is [IO.FileInfo]) { $t.Add($f) } } }
    , $t
}
function Measure-Item([IO.FileSystemInfo]$i) {
    if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { return [double]0 }   # jamais suivre un lien
    if ($i -is [IO.DirectoryInfo]) {
        $s = [double]0; try { foreach ($c in $i.EnumerateFileSystemInfos()) { $s += Measure-Item $c } } catch {}; return $s }
    return [double]$i.Length
}
function Remove-Item-Safe([IO.FileSystemInfo]$i) {
    # renvoie le nombre d'octets reellement liberes
    if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { return [double]0 }
    if ($i -is [IO.DirectoryInfo]) {
        $s = [double]0
        try { foreach ($c in @($i.EnumerateFileSystemInfos())) { $s += Remove-Item-Safe $c } } catch {}
        try { $i.Delete() } catch {}   # echoue simplement s'il reste un fichier verrouille
        return $s
    }
    $len = [double]$i.Length
    try { if ($i.IsReadOnly) { $i.IsReadOnly = $false }; $i.Delete(); return $len } catch { return [double]0 }
}
function Get-RecycleSize { try { $s = [double]0; foreach ($it in (New-Object -ComObject Shell.Application).NameSpace(10).Items()) { $s += [double]$it.Size }; $s } catch { [double]0 } }
function Measure-Cat($c) {
    if ($c.Special -eq 'recycle') { return Get-RecycleSize }
    $s = [double]0; foreach ($i in (Get-Targets $c)) { $s += Measure-Item $i; [System.Windows.Forms.Application]::DoEvents() }; $s
}
function Clear-Cat($c) {
    if ($c.Special -eq 'recycle') { $b = Get-RecycleSize; Clear-RecycleBin -Force -EA SilentlyContinue; return $b - (Get-RecycleSize) }
    $s = [double]0; foreach ($i in (Get-Targets $c)) { $s += Remove-Item-Safe $i; [System.Windows.Forms.Application]::DoEvents() }; $s
}
function Format-Size([double]$b) {
    if ($b -ge 1GB) { '{0:N2} Go' -f ($b / 1GB) } elseif ($b -ge 1MB) { '{0:N0} Mo' -f ($b / 1MB) } elseif ($b -gt 0) { '{0:N0} Ko' -f ($b / 1KB) } else { '0' }
}

# ---------- interface ----------
$form = New-Object Windows.Forms.Form
$form.Text = 'Nettoyeur' + $(if ($isAdmin) { ' (administrateur)' } else { '' })
$form.Size = New-Object Drawing.Size(780, 560); $form.StartPosition = 'CenterScreen'
$form.Font = New-Object Drawing.Font('Segoe UI', 9.5); $form.MinimumSize = $form.Size

$lv = New-Object Windows.Forms.ListView
$lv.View = 'Details'; $lv.CheckBoxes = $true; $lv.FullRowSelect = $true
$lv.Location = New-Object Drawing.Point(12, 12); $lv.Size = New-Object Drawing.Size(740, 400); $lv.Anchor = 'Top,Bottom,Left,Right'
[void]$lv.Columns.Add('Élément', 250); [void]$lv.Columns.Add('Taille', 90, 'Right'); [void]$lv.Columns.Add('Remarque', 380)
foreach ($c in $cats) {
    $it = New-Object Windows.Forms.ListViewItem($c.N)
    [void]$it.SubItems.Add('-')
    $note = if ($c.Admin -and -not $isAdmin) { 'Nécessite les droits administrateur' } else { [string]$c.Note }
    [void]$it.SubItems.Add($note)
    $it.Tag = $c
    if ($c.Admin -and -not $isAdmin) { $it.ForeColor = [Drawing.Color]::Gray; $it.Checked = $false } else { $it.Checked = [bool]$c.On }
    [void]$lv.Items.Add($it)
}
$lv.Add_ItemCheck({ param($s, $e) $c = $lv.Items[$e.Index].Tag; if ($c.Admin -and -not $isAdmin) { $e.NewValue = 'Unchecked' } })
$form.Controls.Add($lv)

$status = New-Object Windows.Forms.Label
$status.Location = New-Object Drawing.Point(12, 420); $status.Size = New-Object Drawing.Size(740, 24); $status.Anchor = 'Bottom,Left,Right'
$status.Text = 'Cliquez sur Analyser pour voir ce qui peut être libéré. Rien n''est supprimé sans confirmation.'
$form.Controls.Add($status)

function New-Btn($text, $x, $w) {
    $b = New-Object Windows.Forms.Button; $b.Text = $text; $b.Size = New-Object Drawing.Size($w, 34)
    $b.Location = New-Object Drawing.Point($x, 456); $b.Anchor = 'Bottom,Left'; $form.Controls.Add($b); $b }
$bAnalyse = New-Btn 'Analyser' 12 120
$bClean = New-Btn 'Nettoyer' 142 120
$bStartup = New-Btn 'Programmes au démarrage' 272 200
if (-not $isAdmin) { $bAdmin = New-Btn 'Relancer en administrateur' 482 200 }

function Set-Busy($on) { foreach ($b in @($bAnalyse, $bClean, $bStartup, $bAdmin)) { if ($b) { $b.Enabled = -not $on } }; $form.Cursor = if ($on) { 'WaitCursor' } else { 'Default' } }

function Invoke-Analyse {
    Set-Busy $true; $total = [double]0
    foreach ($it in $lv.Items) {
        $c = $it.Tag
        if ($c.Admin -and -not $isAdmin) { continue }
        $status.Text = "Analyse : $($c.N)..."; [Windows.Forms.Application]::DoEvents()
        $size = Measure-Cat $c; $c.Size = $size
        $it.SubItems[1].Text = Format-Size $size
        if ($it.Checked) { $total += $size }
    }
    $status.Text = "Analyse terminée : $(Format-Size $total) à libérer dans les éléments cochés."
    Set-Busy $false
}
$bAnalyse.Add_Click({ Invoke-Analyse })

$bClean.Add_Click({
    $sel = @($lv.Items | Where-Object { $_.Checked } | ForEach-Object { $_.Tag })
    if (-not $sel) { [void][Windows.Forms.MessageBox]::Show('Cochez au moins un élément.', 'Nettoyeur'); return }
    $open = @($sel | Where-Object { $_.Proc -and (Get-Process -Name $_.Proc -EA SilentlyContinue) } | ForEach-Object { $_.N })
    $msg = "Nettoyer : `n - " + (($sel | ForEach-Object { $_.N }) -join "`n - ")
    if ($open) { $msg += "`n`nAttention, programme ouvert pour : " + ($open -join ', ') + ".`nSes fichiers en cours d'utilisation seront ignorés (fermez-le pour un nettoyage complet)." }
    if ([Windows.Forms.MessageBox]::Show($msg + "`n`nContinuer ?", 'Nettoyeur', 'YesNo', 'Question') -ne 'Yes') { return }
    Set-Busy $true; $freed = [double]0
    foreach ($c in $sel) { $status.Text = "Nettoyage : $($c.N)..."; [Windows.Forms.Application]::DoEvents(); $freed += Clear-Cat $c }
    Set-Busy $false
    Invoke-Analyse
    $status.Text = "Nettoyage terminé : $(Format-Size $freed) libérés. (Ce qui reste était en cours d'utilisation.)"
})
$bStartup.Add_Click({ Start-Process 'ms-settings:startupapps' })
if ($bAdmin) { $bAdmin.Add_Click({
    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$PSCommandPath`""
        $form.Close()
    } catch { $status.Text = 'Relance en administrateur annulée.' } }) }

[void]$form.ShowDialog()
