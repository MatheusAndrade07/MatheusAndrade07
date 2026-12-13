$ErrorActionPreference = 'Stop'
$perfil = $env:GITHUB_REPOSITORY_OWNER ?? 'MatheusAndrade07'
$api = 'https://api.github.com'
$cabecalhos = @{ Accept = 'application/vnd.github+json' }
if ($env:GH_TOKEN) {
    $cabecalhos.Authorization = "Bearer $env:GH_TOKEN"
}

function Consultar-GitHub([string]$caminho) {
    $resposta = Invoke-RestMethod -Uri "$api$caminho" -Headers $cabecalhos -TimeoutSec 20
    return $resposta
}

$repositorios = for ($pagina = 1; ; $pagina++) {
    $lote = @(Consultar-GitHub "/users/$perfil/repos?type=owner&per_page=100&page=$pagina")
    $lote | Where-Object { -not $_.private -and -not $_.fork -and $_.name -ne $perfil }
    if ($lote.Count -lt 100) { break }
}

$contagem = @{}
foreach ($repositorio in $repositorios) {
    $resultado = Consultar-GitHub "/repos/$($repositorio.full_name)/languages"
    foreach ($linguagem in $resultado.PSObject.Properties) {
        $contagem[$linguagem.Name] += [long]$linguagem.Value
    }
}

$total = ($contagem.Values | Measure-Object -Sum).Sum
if ($total -le 0) {
    throw 'O GitHub não retornou bytes de linguagem para os repositórios públicos.'
}

$ordenadas = $contagem.GetEnumerator() | Sort-Object @{ Expression = 'Value'; Descending = $true }, Name
$principais = @($ordenadas | Select-Object -First 5)
$outras = ($ordenadas | Select-Object -Skip 5 | Measure-Object -Property Value -Sum).Sum
if ($outras -gt 0) {
    $principais += @{ Name = 'Outras'; Value = $outras }
}

$cores = @('#a78bfa', '#67e8f9', '#f9a8d4', '#86efac', '#fcd34d', '#a5b4fc')
$portugues = [cultureinfo]::GetCultureInfo('pt-BR')
$invariante = [cultureinfo]::InvariantCulture
$altura = 117 + $principais.Count * 27
$x = 24.0
$segmentos = for ($i = 0; $i -lt $principais.Count; $i++) {
    $largura = 432 * ($principais[$i].Value / $total)
    '<rect x="{0}" y="69" width="{1}" height="11" fill="{2}"/>' -f $x.ToString('F3', $invariante), $largura.ToString('F3', $invariante), $cores[$i]
    $x += $largura
}
$linhas = for ($i = 0; $i -lt $principais.Count; $i++) {
    $nome = [System.Net.WebUtility]::HtmlEncode($principais[$i].Name)
    $percentual = (100 * $principais[$i].Value / $total).ToString('0.#', $portugues) + '%'
    $y = 110 + $i * 27
    '<circle cx="29" cy="{0}" r="4" fill="{1}"/><text x="43" y="{2}">{3}</text><text x="455" y="{2}" text-anchor="end" fill="#ddd6fe">{4}</text>' -f ($y - 4), $cores[$i], $y, $nome, $percentual
}
$descricao = foreach ($item in $principais) {
    $nome = [System.Net.WebUtility]::HtmlEncode($item.Name)
    $percentual = (100 * $item.Value / $total).ToString('0.#', $portugues)
    "${nome}: $percentual%"
}

$cartao = @"
<svg xmlns="http://www.w3.org/2000/svg" width="480" height="$altura" viewBox="0 0 480 $altura" role="img" aria-labelledby="titulo descricao">
  <title id="titulo">Linguagens nos repositórios públicos</title>
  <desc id="descricao">$($descricao -join '; ')</desc>
  <rect x="0.5" y="0.5" width="479" height="$($altura - 1)" rx="15" fill="#181126" stroke="#493674"/>
  <text x="24" y="36" font-family="system-ui, sans-serif" font-size="20" font-weight="700" fill="#faf5ff">Linguagens nos repositórios públicos</text>
  <text x="24" y="55" font-family="system-ui, sans-serif" font-size="12" fill="#c4b5fd">Distribuição por bytes de código</text>
  <clipPath id="barra"><rect x="24" y="69" width="432" height="11" rx="5.5"/></clipPath>
  <g clip-path="url(#barra)">$($segmentos -join '')</g>
  <g font-family="system-ui, sans-serif" font-size="14" fill="#f5f3ff">$($linhas -join '')</g>
</svg>
"@

$pasta = Join-Path $PSScriptRoot '../assets'
New-Item -ItemType Directory -Path $pasta -Force | Out-Null
[System.IO.File]::WriteAllText((Join-Path $pasta 'linguagens.svg'), $cartao.Replace("`r`n", "`n") + "`n")
Write-Output "Distribuição gerada a partir de $(@($repositorios).Count) repositórios públicos."
