#!/usr/bin/env bash
# RelayGo 一键全自动部署脚本 (Cloudflare Workers + KV + Telegram Webhook)
#
# 配置分离（脱敏）机制:
#   - wrangler.toml        公开干净模板，本脚本绝不修改、绝不写入真实 KV id / 域名
#   - wrangler.local.toml  本地真实部署配置，由本脚本从模板自动生成并回填，已被 .gitignore 排除，请勿提交
#   - secrets.env          凭据与个性化配置（BOT_TOKEN / OWNER_ID / CUSTOM_DOMAIN / WEBHOOK_SECRET 等）
#
# 用法: 先把 secrets.example 复制为 secrets.env 并填好必填项，然后运行 bash deploy.sh
set -euo pipefail
cd "$(dirname "$0")"

G='\033[32m'; Y='\033[33m'; R='\033[31m'; B='\033[36m'; N='\033[0m'
info()  { echo -e "${B}[部署]${N} $*"; }
ok()    { echo -e "${G}[完成]${N} $*"; }
warn()  { echo -e "${Y}[警告]${N} $*"; }
fail()  { echo -e "${R}[失败]${N} $*" >&2; exit 1; }

TEMPLATE="wrangler.toml"
LOCAL_CFG="wrangler.local.toml"
WRANGLER=(npx --yes wrangler)

# 所有 wrangler 调用统一追加 -c wrangler.local.toml（真实配置），避免触碰公开模板 wrangler.toml
wrc() { "${WRANGLER[@]}" "$@" -c "$LOCAL_CFG"; }

# 简易 URL 编码（用于 setWebhook 的 secret_token 参数）
urlencode() {
    local s="$1" out="" c i
    for (( i=0; i<${#s}; i++ )); do
        c="${s:i:1}"
        case "$c" in
            [A-Za-z0-9.~_-]) out+="$c" ;;
            *) printf -v h '%%%02X' "'$c"; out+="$h" ;;
        esac
    done
    printf '%s' "$out"
}

# 以 wrangler.toml 为模板生成本地配置骨架（KV id 稍后回填，绝不改写公开模板）
generate_local_cfg() {
    {
        echo "# 本文件由 deploy.sh 自动生成为本地真实部署配置：已被 .gitignore 排除，请勿提交。"
        echo "# 如需重新生成：删除本文件后重新运行 bash deploy.sh。"
        # 剥离模板中的注释与空行，避免上游占位提示进入本地配置
        grep -vE '^[[:space:]]*(#|$)' "$TEMPLATE"
        if [ -n "$CUSTOM_DOMAIN" ]; then
            echo ""
            echo "# 自定义域名（来自 secrets.env 的 CUSTOM_DOMAIN）"
            echo "routes = ["
            echo "  { pattern = \"${CUSTOM_DOMAIN}\", custom_domain = true }"
            echo "]"
        fi
    } > "$LOCAL_CFG"
}

# ---------- 1. 读取凭据 ----------
if [ -f secrets.env ]; then
    # shellcheck disable=SC1091
    source secrets.env
    ok "已加载 secrets.env"
fi

: "${CLOUDFLARE_API_TOKEN:=}"; : "${BOT_TOKEN:=}"; : "${OWNER_ID:=}"
: "${CUSTOM_DOMAIN:=}"; : "${WEBHOOK_SECRET:=}"; : "${KV_NAMESPACE_ID:=}"

[ -n "$CLOUDFLARE_API_TOKEN" ] || warn "未提供 CLOUDFLARE_API_TOKEN，将尝试使用已有的 wrangler 登录状态"
[ -n "$BOT_TOKEN" ]  || fail "BOT_TOKEN 未设置（向 @BotFather 获取）"
[ -n "$OWNER_ID" ]   || fail "OWNER_ID 未设置（向 @getidsbot 获取）"
[[ "$OWNER_ID" =~ ^[0-9]+$ ]] || fail "OWNER_ID 必须是纯数字 UID"
if [ -n "$WEBHOOK_SECRET" ] && ! [[ "$WEBHOOK_SECRET" =~ ^[A-Za-z0-9_-]+$ ]]; then
    fail "WEBHOOK_SECRET 仅允许 A-Za-z0-9_- 字符（可用 openssl rand -hex 32 生成）"
fi

info "校验 Telegram Bot Token ..."
GETME=$(curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getMe")
echo "$GETME" | grep -q '"ok":true' || fail "BOT_TOKEN 无效或网络不通: $GETME"
BOT_NAME=$(echo "$GETME" | grep -oE '"username":"[^"]+"' | cut -d'"' -f4)
ok "Bot 校验通过: @${BOT_NAME}"

if [ -n "$CLOUDFLARE_API_TOKEN" ]; then export CLOUDFLARE_API_TOKEN; fi

# ---------- 2. 本地部署配置 wrangler.local.toml ----------
# 不存在时从 wrangler.toml 模板生成；已存在则直接复用（其中可能已有真实 KV id / 域名）
if [ ! -f "$LOCAL_CFG" ]; then
    generate_local_cfg
    ok "已从 wrangler.toml 模板生成 $LOCAL_CFG"
fi

# ---------- 3. Cloudflare 认证 ----------
info "校验 Cloudflare 凭据 ..."
WHOAMI=$(wrc whoami 2>&1) || fail "Cloudflare 认证失败，请检查 API Token 或先执行: npx wrangler login"
if echo "$WHOAMI" | grep -E "logged in|You are logged in|Account" >/dev/null; then
    ok "Cloudflare 认证通过"
else
    warn "无法从 whoami 输出确认登录状态，继续尝试"
fi

# ---------- 4. KV 命名空间 ----------
# KV id 来源优先级: 已有 wrangler.local.toml -> 环境变量 KV_NAMESPACE_ID -> wrangler kv namespace create
KV_ID=""
if grep -q '^\[\[kv_namespaces\]\]' "$LOCAL_CFG"; then
    KV_ID=$(grep -A3 '^\[\[kv_namespaces\]\]' "$LOCAL_CFG" | grep -oE 'id = "[a-f0-9]{32}"' | cut -d'"' -f2 | head -1 || true)
    if [ -n "$KV_ID" ]; then ok "复用 $LOCAL_CFG 中的 KV id"; fi
fi
if [ -z "$KV_ID" ] && [ -n "$KV_NAMESPACE_ID" ]; then
    KV_ID="$KV_NAMESPACE_ID"
    ok "使用环境变量 KV_NAMESPACE_ID 指定的 KV id"
fi

if [ -z "$KV_ID" ]; then
    info "查找/创建 KV 命名空间 ..."
    WORKER_NAME=$(grep -m1 '^name' "$LOCAL_CFG" | cut -d'"' -f2 || true)
    KV_ID=$(wrc kv namespace list 2>/dev/null | node -e "
let d='';process.stdin.on('data',c=>d+=c).on('end',()=>{
  try{const a=JSON.parse(d);const n=a.find(x=>x.title==='${WORKER_NAME}-KV'||x.title==='KV');console.log(n?n.id:'');}
  catch(e){console.log('')}
})") || true
    if [ -z "$KV_ID" ]; then
        CREATE_OUT=$(wrc kv namespace create KV 2>&1) || fail "创建 KV 失败: $CREATE_OUT"
        KV_ID=$(echo "$CREATE_OUT" | grep -oE 'id = "[a-f0-9]{32}"' | cut -d'"' -f2 | head -1 || true)
        if [ -z "$KV_ID" ]; then
            KV_ID=$(echo "$CREATE_OUT" | grep -oE '[a-f0-9]{32}' | head -1 || true)
        fi
        [ -n "$KV_ID" ] || fail "无法从创建输出解析 KV id: $CREATE_OUT"
        ok "已创建 KV 命名空间"
    fi
fi
ok "KV namespace id: $KV_ID"

# KV id 只回填到 wrangler.local.toml，绝不写入公开模板 wrangler.toml
if grep -q '^\[\[kv_namespaces\]\]' "$LOCAL_CFG"; then
    if ! grep -q "id = \"${KV_ID}\"" "$LOCAL_CFG"; then
        sed -i "s/^id = \".*\"/id = \"${KV_ID}\"/" "$LOCAL_CFG"
        ok "已把 KV id 回填到 $LOCAL_CFG"
    fi
else
    {
        echo ""
        echo "# KV 绑定（由 deploy.sh 自动创建并回填）"
        echo "[[kv_namespaces]]"
        echo "binding = \"KV\""
        echo "id = \"${KV_ID}\""
    } >> "$LOCAL_CFG"
    ok "已把 KV 绑定写入 $LOCAL_CFG"
fi

if [ -n "$CUSTOM_DOMAIN" ] && ! grep -qF "pattern = \"${CUSTOM_DOMAIN}\"" "$LOCAL_CFG"; then
    warn "secrets.env 设置了 CUSTOM_DOMAIN，但 $LOCAL_CFG 中没有对应路由"
    warn "请删除 $LOCAL_CFG 后重新运行 deploy.sh，以重新生成本地配置"
fi

# ---------- 5. 部署 Worker ----------
info "部署 Worker（使用配置: $LOCAL_CFG）..."
DEPLOY_OUT=$(wrc deploy 2>&1) || fail "wrangler deploy 失败:
$DEPLOY_OUT"
echo "$DEPLOY_OUT" | tail -5
ok "Worker 已上线"

# ---------- 6. 写入 Secrets ----------
info "写入 Secrets (BOT_TOKEN / OWNER_ID) ..."
printf '%s' "$BOT_TOKEN" | wrc secret put BOT_TOKEN >/dev/null || fail "写入 BOT_TOKEN 失败"
printf '%s' "$OWNER_ID"  | wrc secret put OWNER_ID  >/dev/null || fail "写入 OWNER_ID 失败"
if [ -n "$WEBHOOK_SECRET" ]; then
    info "写入 Secrets (WEBHOOK_SECRET) ..."
    printf '%s' "$WEBHOOK_SECRET" | wrc secret put WEBHOOK_SECRET >/dev/null || fail "写入 WEBHOOK_SECRET 失败"
fi
ok "Secrets 已写入"

# ---------- 7. 设置 Telegram Webhook ----------
# 优先使用自定义域名：Telegram 对 *.workers.dev 存在 TLS 证书验证失败（certificate
# verify failed）问题，webhook 必须指向自有域名，否则用户消息无法送达。
if [ -n "$CUSTOM_DOMAIN" ]; then
    WEBHOOK_URL="https://${CUSTOM_DOMAIN}/webhook"
else
    WORKER_URL=$(echo "$DEPLOY_OUT" | grep -oE 'https://[a-zA-Z0-9.-]+\.workers\.dev' | head -1 || true)
    [ -n "$WORKER_URL" ] || fail "部署成功但未解析到 workers.dev 域名:
$DEPLOY_OUT"
    WEBHOOK_URL="${WORKER_URL}/webhook"
    warn "未配置 CUSTOM_DOMAIN，回退使用 workers.dev 域名（Telegram 侧可能出现 SSL 证书错误）"
fi

if [ -n "$WEBHOOK_SECRET" ]; then
    info "设置 Telegram Webhook -> ${WEBHOOK_URL}（携带 secret_token 验签）..."
    HOOK=$(curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/setWebhook?url=${WEBHOOK_URL}&secret_token=$(urlencode "$WEBHOOK_SECRET")&drop_pending_updates=false")
else
    info "设置 Telegram Webhook -> ${WEBHOOK_URL} ..."
    HOOK=$(curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/setWebhook?url=${WEBHOOK_URL}&drop_pending_updates=false")
fi
echo "$HOOK" | grep -q '"ok":true' || fail "setWebhook 失败: $HOOK"
ok "Webhook 已指向 ${WEBHOOK_URL}"

# ---------- 8. 最终校验 ----------
sleep 2
CHECK=$(curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getWebhookInfo")
echo "$CHECK" | grep -q "\"url\":\"${WEBHOOK_URL}\"" && ok "Webhook 校验通过" || warn "请人工核对: $CHECK"

echo
ok "🎉 全部完成! 接下来:"
echo "  1. 给 @${BOT_NAME} 发送 /start, 应收到欢迎消息"
echo "  2. 把机器人拉进已开启话题(Topics)的群组并设为管理员(需'管理话题'权限)"
echo "  3. 未自动绑定时在群里发送 /bind"
