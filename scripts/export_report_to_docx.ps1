param(
    [string]$InputPath = (Join-Path (Split-Path -Parent $PSScriptRoot) "PROJECT_REPORT.md"),
    [string]$OutputPath = (Join-Path (Split-Path -Parent $PSScriptRoot) "MedTriage_Project_Report.docx")
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Escape-XmlText {
    param([string]$Text)
    if ($null -eq $Text) { return "" }
    return [System.Security.SecurityElement]::Escape($Text)
}

function Strip-Markdown {
    param([string]$Text)

    $value = $Text
    $value = $value -replace '\[(.*?)\]\((.*?)\)', '$1 ($2)'
    $value = $value -replace '\*\*(.*?)\*\*', '$1'
    $value = $value -replace '`', ''
    return $value.Trim()
}

function New-ParagraphXml {
    param(
        [string]$Text,
        [int]$Size = 22,
        [bool]$Bold = $false,
        [bool]$Center = $false,
        [int]$SpacingBefore = 0,
        [int]$SpacingAfter = 120
    )

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return "<w:p/>"
    }

    $escaped = Escape-XmlText (Strip-Markdown $Text)
    $jcXml = ""
    if ($Center) {
        $jcXml = "<w:jc w:val='center'/>"
    }

    $boldXml = ""
    if ($Bold) {
        $boldXml = "<w:b/>"
    }

    return @"
<w:p>
  <w:pPr>
    <w:spacing w:before="$SpacingBefore" w:after="$SpacingAfter"/>
    $jcXml
  </w:pPr>
  <w:r>
    <w:rPr>
      $boldXml
      <w:sz w:val="$Size"/>
      <w:szCs w:val="$Size"/>
    </w:rPr>
    <w:t xml:space="preserve">$escaped</w:t>
  </w:r>
</w:p>
"@
}

if (-not (Test-Path -LiteralPath $InputPath)) {
    throw "Input report file not found: $InputPath"
}

$outputExtension = [System.IO.Path]::GetExtension($OutputPath)
if ($outputExtension -ne ".docx") {
    throw "Output path must end with .docx"
}

$lines = Get-Content -LiteralPath $InputPath
$paragraphs = New-Object System.Collections.Generic.List[string]

foreach ($line in $lines) {
    $trimmed = $line.Trim()

    if ($trimmed -eq "") {
        $paragraphs.Add("<w:p/>")
        continue
    }

    if ($trimmed.StartsWith("# ")) {
        $paragraphs.Add((New-ParagraphXml -Text $trimmed.Substring(2) -Size 32 -Bold $true -Center $true -SpacingAfter 260))
        continue
    }

    if ($trimmed.StartsWith("## ")) {
        $paragraphs.Add((New-ParagraphXml -Text $trimmed.Substring(3) -Size 28 -Bold $true -SpacingBefore 220 -SpacingAfter 140))
        continue
    }

    if ($trimmed -match '^\|[- ]+\|') {
        continue
    }

    if ($trimmed.StartsWith("|")) {
        $cells = $trimmed.Trim("|").Split("|") | ForEach-Object { $_.Trim() }
        $tableText = $cells -join " | "
        $paragraphs.Add((New-ParagraphXml -Text $tableText -Size 20 -Bold $false -SpacingAfter 80))
        continue
    }

    $paragraphs.Add((New-ParagraphXml -Text $trimmed))
}

$documentXml = @"
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    $($paragraphs -join "`n")
    <w:sectPr>
      <w:pgSz w:w="12240" w:h="15840"/>
      <w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/>
    </w:sectPr>
  </w:body>
</w:document>
"@

$created = (Get-Date).ToUniversalTime().ToString("s") + "Z"
$coreXml = @"
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:dcmitype="http://purl.org/dc/dcmitype/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <dc:title>MedTriage Project Report</dc:title>
  <dc:subject>Multi-Agent System Project Report</dc:subject>
  <dc:creator>Codex</dc:creator>
  <cp:lastModifiedBy>Codex</cp:lastModifiedBy>
  <dcterms:created xsi:type="dcterms:W3CDTF">$created</dcterms:created>
  <dcterms:modified xsi:type="dcterms:W3CDTF">$created</dcterms:modified>
</cp:coreProperties>
"@

$appXml = @"
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">
  <Application>Microsoft Office Word</Application>
  <DocSecurity>0</DocSecurity>
  <ScaleCrop>false</ScaleCrop>
  <Company>OpenAI</Company>
  <LinksUpToDate>false</LinksUpToDate>
  <SharedDoc>false</SharedDoc>
  <HyperlinksChanged>false</HyperlinksChanged>
  <AppVersion>16.0000</AppVersion>
</Properties>
"@

$relsXml = @"
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
</Relationships>
"@

$contentTypesXml = @"
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
  <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
</Types>
"@

$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("medtriage-docx-" + [guid]::NewGuid().ToString("N"))
$packageRoot = Join-Path $tempRoot "package"
New-Item -ItemType Directory -Path $packageRoot | Out-Null
New-Item -ItemType Directory -Path (Join-Path $packageRoot "_rels") | Out-Null
New-Item -ItemType Directory -Path (Join-Path $packageRoot "docProps") | Out-Null
New-Item -ItemType Directory -Path (Join-Path $packageRoot "word") | Out-Null

Set-Content -LiteralPath (Join-Path $packageRoot "[Content_Types].xml") -Value $contentTypesXml -Encoding UTF8
Set-Content -LiteralPath (Join-Path $packageRoot "_rels\.rels") -Value $relsXml -Encoding UTF8
Set-Content -LiteralPath (Join-Path $packageRoot "docProps\core.xml") -Value $coreXml -Encoding UTF8
Set-Content -LiteralPath (Join-Path $packageRoot "docProps\app.xml") -Value $appXml -Encoding UTF8
Set-Content -LiteralPath (Join-Path $packageRoot "word\document.xml") -Value $documentXml -Encoding UTF8

$outputFullPath = [System.IO.Path]::GetFullPath($OutputPath)
$zipPath = [System.IO.Path]::ChangeExtension($outputFullPath, ".zip")

if (Test-Path -LiteralPath $outputFullPath) {
    Remove-Item -LiteralPath $outputFullPath -Force
}
if (Test-Path -LiteralPath $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($packageRoot, $zipPath)
Move-Item -LiteralPath $zipPath -Destination $outputFullPath -Force
Remove-Item -LiteralPath $tempRoot -Recurse -Force

Write-Output "Created $outputFullPath"
