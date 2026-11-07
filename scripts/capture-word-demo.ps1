# Capture real Microsoft Word window frames for docs/demo.gif.
# Requires Word installed. Outputs word-00.png … into docs/_demo-frames.
# Chinese Office installs often refuse UILanguageTag=en-us (account lock).
# We still paste real RTF into Word, then paint a compact English ribbon chrome
# over the localized UI so the README demo reads as English Word.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class WinDemo {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);
  [StructLayout(LayoutKind.Sequential)]
  public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
}
"@

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$outDir = Join-Path $root 'docs\_demo-frames'
$rtfPath = Join-Path $outDir 'demo-paste.rtf'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
if (-not (Test-Path $rtfPath)) { throw "Missing RTF: $rtfPath — run node scripts/export-demo-rtf.mjs first" }

$WIDTH = 1440
$HEIGHT = 900

$langKey = 'HKCU:\Software\Microsoft\Office\16.0\Common\LanguageResources'
$prevUi = $null
$prevHelp = $null
if (Test-Path $langKey) {
  $prevUi = (Get-ItemProperty -Path $langKey -Name UILanguageTag -ErrorAction SilentlyContinue).UILanguageTag
  $prevHelp = (Get-ItemProperty -Path $langKey -Name HelpLanguageTag -ErrorAction SilentlyContinue).HelpLanguageTag
  Set-ItemProperty -Path $langKey -Name UILanguageTag -Value 'en-us'
  Set-ItemProperty -Path $langKey -Name HelpLanguageTag -Value 'en-us'
  New-ItemProperty -Path $langKey -Name UILanguage -PropertyType DWord -Value 1033 -Force | Out-Null
  New-ItemProperty -Path $langKey -Name HelpLanguage -PropertyType DWord -Value 1033 -Force | Out-Null
}

Get-Process WINWORD -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 800

function Set-ViewFlag($view, [string]$name, $value) {
  try { $view.$name = $value } catch {}
}

function Hide-WordChrome($wordApp) {
  $views = @()
  try { $views += $wordApp.ActiveWindow.View } catch {}
  try { $views += $wordApp.ActiveWindow.ActivePane.View } catch {}
  foreach ($view in $views) {
    Set-ViewFlag $view 'Type' 3 # wdPrintView
    # Leave ShowParagraphs alone — editing marks are fine in the README demo.
    foreach ($flag in @(
      'ShowTabs', 'ShowSpaces', 'ShowObjectAnchors',
      'ShowTextBoundaries', 'ShowHiddenText', 'ShowCropMarks', 'ShowLineNumbers',
      'TableGridlines', 'ShowOptionalBreaks'
    )) {
      Set-ViewFlag $view $flag $false
    }
    try { $view.Zoom.Percentage = 120 } catch {}
  }
  try { $wordApp.ActiveWindow.DocumentMap = $false } catch {}
  try { $wordApp.CommandBars.ExecuteMso('MinimizeRibbon') } catch {}
  try {
    for ($i = $wordApp.TaskPanes.Count; $i -ge 1; $i--) {
      try { $wordApp.TaskPanes.Item($i).Visible = $false } catch {}
    }
  } catch {}
  try { $wordApp.CommandBars.Item('Task Pane').Visible = $false } catch {}
  try {
    $ctp = $wordApp.CustomTaskPanes
    for ($i = $ctp.Count; $i -ge 1; $i--) {
      try { $ctp.Item($i).Visible = $false } catch {}
    }
  } catch {}
  try {
    foreach ($addin in @($wordApp.COMAddIns)) {
      $id = [string]$addin.ProgId
      $desc = [string]$addin.Description
      if ($id -match 'OfficePLUS|WPS|iFly|Youdao|翻译|模板' -or $desc -match 'OfficePLUS|模板') {
        try { [void]($addin.Connect = $false) } catch {}
      }
    }
  } catch {}
  try { $wordApp.ActiveWindow.SetFocus() } catch {}
  try { $wordApp.Selection.HomeKey(6) } catch {} # wdStory
}

function Clear-FormatMarks($wordApp, [IntPtr]$hwnd) {
  # Editing marks (¶) are fine in the demo. Only hide table gridlines so the
  # code block doesn't read as a spreadsheet.
  Hide-WordChrome $wordApp
  try {
    [void][WinDemo]::SetForegroundWindow($hwnd)
    Start-Sleep -Milliseconds 80
    $gridOn = $false
    try { if ($wordApp.ActiveWindow.View.TableGridlines) { $gridOn = $true } } catch {}
    try { if ($wordApp.ActiveWindow.ActivePane.View.TableGridlines) { $gridOn = $true } } catch {}
    if ($gridOn) {
      try { $wordApp.CommandBars.ExecuteMso('TableShowGridlines') } catch {}
      Start-Sleep -Milliseconds 120
    }
  } catch {}
  try { $wordApp.ActiveWindow.View.TableGridlines = $false } catch {}
  try { $wordApp.ActiveWindow.ActivePane.View.TableGridlines = $false } catch {}
}

function Add-EnglishRibbon([System.Drawing.Bitmap]$canvas) {
  $g = [System.Drawing.Graphics]::FromImage($canvas)
  $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

  $ribbonH = 128
  $titleH = 30
  $tabH = 40
  # Opaque cover so no localized ribbon can leak through.
  $bg = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 243, 243, 243))
  $g.FillRectangle($bg, 0, 0, $canvas.Width, $ribbonH + 4)
  $bg.Dispose()

  # Title bar
  $g.FillRectangle([System.Drawing.Brushes]::White, 0, 0, $canvas.Width, $titleH)
  $iconBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 43, 87, 154))
  $g.FillRectangle($iconBrush, 14, 7, 16, 16)
  $iconBrush.Dispose()
  $titleFont = New-Object System.Drawing.Font 'Segoe UI', 10, ([System.Drawing.FontStyle]::Regular)
  $tabFont = New-Object System.Drawing.Font 'Segoe UI', 9.5, ([System.Drawing.FontStyle]::Regular)
  $tabBold = New-Object System.Drawing.Font 'Segoe UI', 9.5, ([System.Drawing.FontStyle]::Bold)
  $smallFont = New-Object System.Drawing.Font 'Segoe UI', 8, ([System.Drawing.FontStyle]::Regular)
  $g.DrawString('Document1 - Word', $titleFont, [System.Drawing.Brushes]::Black, 38, 6)

  $cx = $canvas.Width - 90
  $g.DrawString([char]0x2014, $titleFont, [System.Drawing.Brushes]::DimGray, $cx, 4)
  $g.DrawString([char]0x25A1, $titleFont, [System.Drawing.Brushes]::DimGray, $cx + 28, 5)
  $g.DrawString([char]0x00D7, $titleFont, [System.Drawing.Brushes]::DimGray, $cx + 56, 4)

  # Tab row
  $g.FillRectangle([System.Drawing.Brushes]::White, 0, $titleH, $canvas.Width, $tabH)
  $tabs = @('File', 'Home', 'Insert', 'Draw', 'Design', 'Layout', 'References', 'Mailings', 'Review', 'View', 'Help')
  $x = 18
  $y = $titleH + 10
  foreach ($t in $tabs) {
    $font = if ($t -eq 'Home') { $tabBold } else { $tabFont }
    $brush = if ($t -eq 'Home') {
      [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 25, 25, 25))
    } else {
      [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 90, 90, 90))
    }
    $g.DrawString($t, $font, $brush, $x, $y)
    $sz = $g.MeasureString($t, $font)
    if ($t -eq 'Home') {
      $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 25, 110, 190)), 2.5
      $g.DrawLine($pen, $x, ($titleH + 34), ($x + $sz.Width - 4), ($titleH + 34))
      $pen.Dispose()
    }
    $x += [int]$sz.Width + 18
    $brush.Dispose()
  }

  # Compact English toolbar strip (covers any leftover localized ribbon body).
  $toolTop = $titleH + $tabH
  $toolBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 250, 250, 250))
  $g.FillRectangle($toolBrush, 0, $toolTop, $canvas.Width, ($ribbonH - $toolTop))
  $toolBrush.Dispose()
  $g.DrawString('Paste', $smallFont, [System.Drawing.Brushes]::DimGray, 24, ($toolTop + 10))
  $g.DrawString('Consolas', $smallFont, [System.Drawing.Brushes]::DimGray, 90, ($toolTop + 10))
  $g.DrawString('9', $smallFont, [System.Drawing.Brushes]::DimGray, 170, ($toolTop + 10))
  $g.DrawString('B   I   U', $smallFont, [System.Drawing.Brushes]::DimGray, 210, ($toolTop + 10))
  $g.DrawLine([System.Drawing.Pens]::LightGray, 0, $ribbonH, $canvas.Width, $ribbonH)

  $titleFont.Dispose(); $tabFont.Dispose(); $tabBold.Dispose(); $smallFont.Dispose()
  $g.Dispose()
}

function Capture-Window([IntPtr]$hwnd, [string]$path) {
  $rect = New-Object WinDemo+RECT
  [void][WinDemo]::GetWindowRect($hwnd, [ref]$rect)
  $w = [Math]::Max(1, $rect.Right - $rect.Left)
  $h = [Math]::Max(1, $rect.Bottom - $rect.Top)
  $bmp = New-Object System.Drawing.Bitmap $w, $h
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  # PrintWindow captures the Word HWND even if another app overlaps it.
  $hdc = $g.GetHdc()
  $ok = [WinDemo]::PrintWindow($hwnd, $hdc, 2) # PW_RENDERFULLCONTENT
  $g.ReleaseHdc($hdc)
  if (-not $ok) {
    $g.CopyFromScreen($rect.Left, $rect.Top, 0, 0, (New-Object System.Drawing.Size($w, $h)))
  }

  # Side-crop only. Keep the full page; English ribbon paints over localized chrome.
  $cropL = [int]([Math]::Round($w * 0.01))
  $cropR = [int]([Math]::Round($w * 0.16))
  $cropT = [int]([Math]::Round($h * 0.01))
  $cropB = [int]([Math]::Round($h * 0.01))
  $cw = [Math]::Max(1, $w - $cropL - $cropR)
  $ch = [Math]::Max(1, $h - $cropT - $cropB)
  $src = New-Object System.Drawing.Rectangle $cropL, $cropT, $cw, $ch
  $cropped = $bmp.Clone($src, $bmp.PixelFormat)

  $canvas = New-Object System.Drawing.Bitmap $WIDTH, $HEIGHT
  $cg = [System.Drawing.Graphics]::FromImage($canvas)
  $cg.Clear([System.Drawing.Color]::FromArgb(255, 243, 243, 243))
  $cg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic

  $scale = [Math]::Min($WIDTH / [double]$cw, $HEIGHT / [double]$ch)
  $dw = [int]([Math]::Round($cw * $scale))
  $dh = [int]([Math]::Round($ch * $scale))
  $dx = [int](($WIDTH - $dw) / 2)
  $dy = [int](($HEIGHT - $dh) / 2)
  $cg.DrawImage($cropped, $dx, $dy, $dw, $dh)
  $cg.Dispose()

  Add-EnglishRibbon $canvas
  $canvas.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $canvas.Dispose(); $cropped.Dispose(); $g.Dispose(); $bmp.Dispose()
}

function Restore-UiLanguage {
  if (-not (Test-Path $langKey)) { return }
  if ($null -ne $prevUi -and $prevUi -ne '') {
    Set-ItemProperty -Path $langKey -Name UILanguageTag -Value $prevUi
  }
  if ($null -ne $prevHelp -and $prevHelp -ne '') {
    Set-ItemProperty -Path $langKey -Name HelpLanguageTag -Value $prevHelp
  }
  New-ItemProperty -Path $langKey -Name UILanguage -PropertyType DWord -Value 2052 -Force | Out-Null
  New-ItemProperty -Path $langKey -Name HelpLanguage -PropertyType DWord -Value 2052 -Force | Out-Null
}

$word = $null
$doc = $null
try {
  $word = New-Object -ComObject Word.Application
  $word.Visible = $true
  $word.DisplayAlerts = 0
  Start-Sleep -Milliseconds 900

  $doc = $word.Documents.Add()
  try { $doc.Saved = $true } catch {}
  # Prefer an English document name when the UI allows it.
  try { $word.ActiveWindow.Caption = 'Document1' } catch {}
  $doc.PageSetup.PageWidth = 595.3   # A4
  $doc.PageSetup.PageHeight = 841.9
  $doc.PageSetup.LeftMargin = 54
  $doc.PageSetup.RightMargin = 54
  $doc.PageSetup.TopMargin = 54
  $doc.PageSetup.BottomMargin = 54

  Hide-WordChrome $word
  Start-Sleep -Milliseconds 400
  Hide-WordChrome $word

  $hwnd = [IntPtr]::Zero
  for ($t = 0; $t -lt 40; $t++) {
    try {
      $raw = $word.Hwnd
      if (-not $raw) { $raw = $word.ActiveWindow.Hwnd }
      if ($raw) { $hwnd = [IntPtr]$raw; break }
    } catch {}
    Start-Sleep -Milliseconds 150
  }
  if ($hwnd -eq [IntPtr]::Zero) {
    $p = Get-Process WINWORD -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p -and $p.MainWindowHandle -ne 0) { $hwnd = [IntPtr]$p.MainWindowHandle }
  }
  if ($hwnd -eq [IntPtr]::Zero) { throw 'Could not resolve Word window handle' }

  [void][WinDemo]::ShowWindow($hwnd, 5) # SW_SHOW
  Start-Sleep -Milliseconds 200
  [void][WinDemo]::MoveWindow($hwnd, 40, 40, $WIDTH, $HEIGHT, $true)
  [void][WinDemo]::SetForegroundWindow($hwnd)
  Start-Sleep -Milliseconds 900

  Hide-WordChrome $word
  Clear-FormatMarks $word $hwnd
  Hide-WordChrome $word
  Start-Sleep -Milliseconds 250
  Capture-Window $hwnd (Join-Path $outDir 'word-00.png')

  $rtf = [System.IO.File]::ReadAllText($rtfPath, [System.Text.Encoding]::UTF8)
  $data = New-Object System.Windows.Forms.DataObject
  $data.SetData([System.Windows.Forms.DataFormats]::Rtf, $false, $rtf)
  [System.Windows.Forms.Clipboard]::SetDataObject($data, $true)
  Start-Sleep -Milliseconds 250

  Hide-WordChrome $word
  Clear-FormatMarks $word $hwnd
  [void][WinDemo]::SetForegroundWindow($hwnd)
  Start-Sleep -Milliseconds 200
  Capture-Window $hwnd (Join-Path $outDir 'word-01.png')

  # InsertFile keeps RTF styling; avoids Word remapping paste to Merge Formatting.
  $word.Selection.HomeKey(6) | Out-Null
  $doc.Content.InsertFile($rtfPath) | Out-Null
  Start-Sleep -Milliseconds 1000

  Hide-WordChrome $word
  Clear-FormatMarks $word $hwnd
  Clear-FormatMarks $word $hwnd
  [void][WinDemo]::SetForegroundWindow($hwnd)
  Start-Sleep -Milliseconds 350
  Capture-Window $hwnd (Join-Path $outDir 'word-02.png')

  Hide-WordChrome $word
  Clear-FormatMarks $word $hwnd
  Start-Sleep -Milliseconds 200
  Capture-Window $hwnd (Join-Path $outDir 'word-03.png')

  Write-Host "WORD_FRAMES_OK → $outDir (English chrome + real Word paste)"
}
finally {
  try { if ($doc) { $doc.Close($false) } } catch {}
  try { if ($word) { $word.Quit([ref]$false) } } catch {}
  try {
    if ($word) { [System.Runtime.Interopservices.Marshal]::ReleaseComObject($word) | Out-Null }
  } catch {}
  Get-Process WINWORD -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Restore-UiLanguage
  [GC]::Collect(); [GC]::WaitForPendingFinalizers()
}
