param(
    [switch]$HtmlOnly,
    [string]$PdfPath
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$htmlPath = Join-Path $root 'english_cheatsheet.html'
if (-not $PdfPath) { $PdfPath = Join-Path $root 'english_cheatsheet.pdf' }
if (-not (Test-Path $htmlPath)) { throw "Built HTML not found: $htmlPath" }

$html = [IO.File]::ReadAllText($htmlPath)
if ([string]::IsNullOrWhiteSpace($html)) { throw 'Built HTML is empty.' }

function Count-Matches([string]$text, [string]$pattern) {
    return ([regex]::Matches($text, $pattern)).Count
}

$sections = Count-Matches $html '<section\b'
$h2 = Count-Matches $html '<h2\b'
$footers = Count-Matches $html 'class="footer"'
$images = Count-Matches $html '<img\b|<svg\b'
$imports = Count-Matches $html '@import|https?://|//[^/\s]+'
$debug = Count-Matches $html 'console\.log|var_dump|debugger'
$tocLinks = Count-Matches $html '<a href="#s\d+">'
$footerChildren = Count-Matches $html '</div>\s*<div class="footer">'
if ($sections -ne 25) { throw "Expected 25 sections, found $sections." }
if ($h2 -ne 24) { throw "Expected 24 h2 headings, found $h2." }
if ($footers -ne $sections) { throw "Footer count ($footers) differs from section count ($sections)." }
if ($footerChildren -ne $sections) { throw "Footer placement is invalid: expected one footer after each content container, found $footerChildren." }
if ($images -ne 0) { throw "Images or SVG found: $images." }
if ($imports -ne 0) { throw "External imports or URLs found: $imports." }
if ($debug -ne 0) { throw "Debug statements found: $debug." }
if ($tocLinks -ne 24) { throw "Expected 24 TOC links, found $tocLinks." }
$prepositions = [regex]::Match($html, '(?is)<section\b[^>]*data-slug="prepositions"[^>]*>.*?</section>')
if (-not $prepositions.Success) { throw 'Prepositions section not found.' }
if ($prepositions.Value -match '(?i)used\s+to') { throw 'used to must not be in the prepositions section.' }
$pages = [regex]::Matches($html, '(?s)<section\b[^>]*>.*?</section>')
if ($pages.Count -ne $sections) { throw 'Invalid section markup.' }
foreach ($id in 0..($sections - 1)) {
    $page = $pages[$id].Value
    if ($page -notmatch ('\bid="s{0}"' -f $id) -or $page -notmatch ('data-order="{0}"' -f $id)) { throw "Invalid section order at s$id." }
    if ($id -gt 0) {
        $link = '<a class="page-link" href="#s{0}"><span>[^<]+</span><b>{1:00}</b></a>' -f $id, ($id + 1)
        if ((Count-Matches $pages[0].Value $link) -ne 1) { throw "Invalid cover link for s$id." }
    }
    if ($id -gt 0 -and $page -notmatch ('<h2>{0}\.\s' -f $id)) { throw "Invalid heading in s$id." }
    if ((Count-Matches $page 'class="footer"') -ne 1) { throw "Invalid footer in s$id." }
}
foreach ($attr in 'id','data-topic','data-slug') {
    $values = [regex]::Matches($html, ('\s{0}="([^"]+)"' -f $attr)) | ForEach-Object { $_.Groups[1].Value }
    if ($values | Group-Object | Where-Object Count -gt 1) { throw "Duplicate $attr." }
}

Write-Output "HTML OK: sections=$sections, h2=$h2, footers=$footers, images=$images, external=$imports"

if (-not $HtmlOnly) {
    if (-not (Test-Path $pdfPath)) { throw "PDF not found: $pdfPath" }
    $pdfBytes = [IO.File]::ReadAllBytes($pdfPath)
    if ($pdfBytes.Length -lt 1000 -or [Text.Encoding]::ASCII.GetString($pdfBytes, 0, 5) -ne '%PDF-') { throw 'PDF is invalid or empty.' }
    $pdfText = [Text.Encoding]::GetEncoding(1252).GetString($pdfBytes)
    $pageObjects = ([regex]::Matches($pdfText, '/Type\s*/Page(?!s)')).Count
    $imageObjects = ([regex]::Matches($pdfText, '/Subtype\s*/Image')).Count
    if ($pageObjects -ne $sections) { throw "PDF page count ($pageObjects) differs from section count ($sections); each section must occupy exactly one page." }
    if ($pdfText -notmatch '/ToUnicode\b') { throw 'PDF text mapping is missing.' }
    if ($imageObjects -ne 0) { throw "Images found in PDF: $imageObjects." }
    if ($pdfText -match '(?i)travel|pronunciation|vocabulary|\breading\b|\bstory\b') { throw 'Forbidden content found in PDF.' }
    Write-Output "PDF OK: bytes=$($pdfBytes.Length), pages=$pageObjects, images=$imageObjects"
}