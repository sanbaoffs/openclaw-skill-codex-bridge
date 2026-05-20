# patch-minimax.ps1
# 为 codex-bridge 的 proxy.mjs 注入 MiniMax 支持（原版尚未原生支持 MiniMax）

param(
    [string]$ProxyDir = "$env:USERPROFILE\.codex\codex-bridge",
    [switch]$Force
)

$proxyMjs = Join-Path $ProxyDir "proxy.mjs"

if (-not (Test-Path $proxyMjs)) {
    Write-Error "找不到 proxy.mjs：$proxyMjs"
    exit 1
}

$content = Get-Content -Raw $proxyMjs -Encoding UTF8

# 检查是否已经注入过
if ($content -match 'MINIMAX_KEY' -and -not $Force) {
    Write-Host "[patch-minimax] 已检测到 MINIMAX_KEY，无需重复注入" -ForegroundColor Yellow
    exit 0
}

# 1. 添加 minimax 到有效 provider 列表
$content = $content -replace(
    'const VALID_LOCK_PROVIDERS = new Set\(\["deepseek", "mimo", "openai", "\*"\]\);',
    'const VALID_LOCK_PROVIDERS = new Set(["deepseek", "mimo", "openai", "minimax", "*"]);'
)

# 2. 添加 MINIMAX 配置块（在 DEEPSEEK_MODELS 之后）
$minimaxBlock = @"

const MINIMAX_BASE = process.env.MINIMAX_BASE_URL || "https://api.minimax.chat/v1";
const MINIMAX_KEY = process.env.MINIMAX_API_KEY || "";
const MINIMAX_MODELS = parseCsv(process.env.MINIMAX_MODELS || "MiniMax-M2.7,MiniMax-M2.5,MiniMax-M2");
"@

$content = $content -replace(
    '(const DEEPSEEK_MODELS = parseCsv\(process\.env\.DEEPSEEK_MODELS \|\| "deepseek-v4-pro,deepseek-v4-flash"\);)',
    "`$1`n$minimaxBlock"
)

# 3. 添加 minimax 到 OAI_COMPAT_PROVIDERS
$content = $content -replace(
    'deepseek: \{ base: DEEPSEEK_BASE, key: DEEPSEEK_KEY, models: DEEPSEEK_MODELS, defaultModel: DEEPSEEK_MODELS\[0\] \|\| "deepseek-v4-pro", envKey: "DEEPSEEK_API_KEY" \},\s*mimo:',
    'deepseek: { base: DEEPSEEK_BASE, key: DEEPSEEK_KEY, models: DEEPSEEK_MODELS, defaultModel: DEEPSEEK_MODELS[0] || "deepseek-v4-pro", envKey: "DEEPSEEK_API_KEY" },'
    + "`n  minimax:  { base: MINIMAX_BASE,  key: MINIMAX_KEY,  models: MINIMAX_MODELS,  defaultModel: MINIMAX_MODELS[0]  || "MiniMax-M2.7",    envKey: "MINIMAX_API_KEY"  }," + "`n  mimo:"
)

# 4. 更新 MODEL_CATALOG 初始化（添加 minimax 列表）
$content = $content -replace(
    'const out = \{ deepseek: \[\], mimo: \[\], openai: \[\] \};',
    'const out = { deepseek: [], mimo: [], openai: [], minimax: [] };'
)

# 5. 更新 model catalog 推理逻辑（添加 minimax 检测）
$content = $content -replace(
    'else if \(s\.startsWith\("mimo"\) \|\| s\.startsWith\("xiaomi"\)\) p = "mimo";',
    'else if (s.startsWith("mimo") || s.startsWith("xiaomi")) p = "mimo";'
    + "`n        else if (s.startsWith(""minimax"") || s.startsWith(""MiniMax"")) p = ""minimax"";"
)

# 6. 更新 console.log（model_catalog loaded）
$content = $content -replace(
    '`\[codex-bridge\] model_catalog: loaded \$\{path\} \(deepseek=\$\{out\.deepseek\.length\}, mimo=\$\{out\.mimo\.length\}, openai=\$\{out\.openai\.length\}\)`',
    '`[codex-bridge] model_catalog: loaded ${path} (deepseek=${out.deepseek.length}, mimo=${out.mimo.length}, openai=${out.openai.length}, minimax=${out.minimax.length})`'
)

# 7. 更新 CATALOG 应用逻辑
$content = $content -replace(
    'if \(CATALOG\.deepseek\.length\) DEEPSEEK_MODELS\.splice\(0, DEEPSEEK_MODELS\.length, \.\.\.CATALOG\.deepseek\);\s*if \(CATALOG\.mimo\.length\)',
    'if (CATALOG.deepseek.length) DEEPSEEK_MODELS.splice(0, DEEPSEEK_MODELS.length, ...CATALOG.deepseek);' + "`n  if (CATALOG.minimax.length) MINIMAX_MODELS.splice(0, MINIMAX_MODELS.length, ...CATALOG.minimax);" + "`n  if (CATALOG.mimo.length)"
)

# 8. 更新启动校验（至少有一个 provider）
$content = $content -replace(
    'if \(!DEEPSEEK_KEY && !OPENAI_KEY && !MIMO_KEY\)',
    'if (!DEEPSEEK_KEY && !OPENAI_KEY && !MIMO_KEY && !MINIMAX_KEY)'
)

# 9. 更新错误信息
$content = $content -replace(
    'set DEEPSEEK_API_KEY, MIMO_API_KEY, and/or OPENAI_API_KEY`\)',
    'set DEEPSEEK_API_KEY, MIMO_API_KEY, MINIMAX_API_KEY and/or OPENAI_API_KEY`)'
)

# 10. 更新 enabledProviders 检测
$content = $content -replace(
    'if \(OPENAI_KEY\) enabledProviders\.add\("openai"\);',
    'if (OPENAI_KEY) enabledProviders.add("openai");' + "`n" + 'if (MINIMAX_KEY) enabledProviders.add("minimax");'
)

Set-Content -Path $proxyMjs -Value $content -Encoding UTF8 -NoNewline
Write-Host "[patch-minimax] 注入完成（共 10 处修改）" -ForegroundColor Green