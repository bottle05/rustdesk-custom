#!/bin/sh
# apply-custom-config-1.5.5.sh — 将 bottle05 自定义配置应用到官方 rustdesk 1.5.5 源码树
#
# 基线: rustdesk/rustdesk 3f009d1 (Cargo.toml version 1.5.5) + libs/hbb_common 4aa4ed2
# 用法: sh apply-custom-config-1.5.5.sh [源码根目录]   (默认当前目录)
# 依赖: python3
#
# 覆盖范围（对应 CUSTOM-CONFIG.md A-D + D2 节，全部逐项幂等，已应用自动跳过）：
#   A. hbb_common/src/config.rs: RENDEZVOUS_SERVERS / RS_PUB_KEY
#   B. src/common.rs: get_api_server_ 兜底 API 默认值、is_public 博客地址
#      （含 2 处单元测试语义同步：test_is_public_matches_custom_blog_url、
#        test_should_use_tcp_proxy_for_api_url 的 admin.rustdesk.com 期望反转）
#   C. src/lang/cn.rs: Website/Slogan_tip/Privacy Statement 文案（Build Date 1.5.5 已为"构建日期"）
#   D. UI 链接: desktop_setting_page.dart About 卡片（官方声明+我的博客）、
#      mobile settings_page.dart（官方声明 + About 官网）-> https://www.bottle05.com:8088/blog/
#      （移动端 About 弹窗/磁贴 rustdesk.com 标签 -> translate('Website')=我的博客；
#        CUSTOM-CONFIG.md "未改待决定" 的移动端 About 链接项已于 US-004 缺口修复移植）
#   D2. desktop_setting_page.dart: 安全页/网络页 bool locked = !isWeb;（便携版也默认锁定）
#   C'. 品牌判定名: src/common.rs is_custom_client -> "RustDesk By Bottle"
#
# 不覆盖（E 类代码级定制，升级时按 CUSTOM-CONFIG.md E 节手动移植）：
#   设置锁定 PIN（默认 7580483）/ Telegram 2FA / BUILD_DATE 常量
#
# 本脚本的输出与 mission-docs/custom-config-1.5.5*.patch 字节等价（已用全新
# 3f009d1 树实测 diff 为空，见 CUSTOM-CONFIG-PORT-1.5.5.md）。

set -e
ROOT="${1:-.}"
API="http://route2.bottle05.com:21114"
BLOG="https://www.bottle05.com:8088/blog/"
PUBKEY="Ji4jnDbpDnmJcMmkyCfRt86dhP8uUoqrgfFmxL8BT7I="
HOST="route2.bottle05.com"
BRAND="RustDesk By Bottle"

command -v python3 >/dev/null 2>&1 || { echo "[FAIL] 需要 python3"; exit 1; }

export _ROOT="$ROOT" _API="$API" _BLOG="$BLOG" _PUBKEY="$PUBKEY" _HOST="$HOST" _BRAND="$BRAND"

python3 - <<'PYEOF'
import os, re, sys

ROOT = os.environ["_ROOT"]
API = os.environ["_API"]
BLOG = os.environ["_BLOG"]
PUBKEY = os.environ["_PUBKEY"]
HOST = os.environ["_HOST"]
BRAND = os.environ["_BRAND"]

fails = 0

def apply(rel, pattern, repl, label, flags=0, expect=1):
    """regex 替换；已应用(SKIP) / 成功(OK) / 锚点不符(FAIL)。expect 为期望命中数。
    幂等判定：替换后文本与原文相同 -> SKIP（已应用或本就是目标值）；
    否则必须命中 expect 处才写入，0 命中且目标片段已在文件中 -> SKIP，其余 FAIL。"""
    global fails
    path = os.path.join(ROOT, rel)
    if not os.path.isfile(path):
        print(f"[FAIL] {label}: 缺少 {rel}")
        fails += 1
        return
    with open(path, encoding="utf-8") as f:
        src = f.read()
    new, n = re.subn(pattern, repl, src, count=0, flags=flags)
    if n == expect:
        if new == src:
            print(f"[SKIP] {label} 已应用/已是目标值")
        else:
            with open(path, "w", encoding="utf-8") as f:
                f.write(new)
            print(f"[OK]   {label}")
    elif n == 0 and repl.strip() in src:
        print(f"[SKIP] {label} 已应用")
    else:
        print(f"[FAIL] {label}: 命中 {n} 处（期望 {expect}），源码结构可能已变化，请人工适配")
        fails += 1

# ---------------- A. 服务器配置 (hbb_common/src/config.rs) ----------------
apply("libs/hbb_common/src/config.rs",
      r'pub const RENDEZVOUS_SERVERS: &\[&str\] = &\[[^\]]*\];[^\n]*',
      f'pub const RENDEZVOUS_SERVERS: &[&str] = &["{HOST}"]; // bottle05 定制：私有 ID 服务器',
      "A1 RENDEZVOUS_SERVERS -> route2.bottle05.com")

apply("libs/hbb_common/src/config.rs",
      r'pub const RS_PUB_KEY: &str = "[^"]*";[^\n]*',
      f'pub const RS_PUB_KEY: &str = "{PUBKEY}"; // bottle05 定制：私有服务器公钥',
      "A2 RS_PUB_KEY -> bottle05 私有公钥")

# ---------------- B. 客户端侧 (src/common.rs) ----------------
apply("src/common.rs",
      r'^    "https?://[^"]*"\.to_owned\(\)[^\n]*$',
      f'    "{API}".to_owned() // bottle05 定制：API 服务器默认值',
      "B1 get_api_server_ 兜底 API 默认值", flags=re.M)

apply("src/common.rs",
      r'pub fn is_public\(url: &str\) -> bool \{.*?\n\}',
      'pub fn is_public(url: &str) -> bool {\n'
      '    // bottle05 定制：仅博客地址判定为 public（与 1.4.1-bottle 一致，实际效果 = 私有服务器永不视为官方公共服务器）\n'
      f'    url.contains("{BLOG}")\n'
      '}',
      "B2 is_public 博客地址", flags=re.S)

# B3 单元测试语义同步（is_public）
apply("src/common.rs",
      r'    fn test_is_public_matches_rustdesk_root_domain\(\) \{.*?\n    \}',
      '    fn test_is_public_matches_custom_blog_url() {\n'
      '        // bottle05 定制：is_public 仅匹配博客地址（原官方按 rustdesk.com 域名判定）\n'
      f'        assert!(is_public("{BLOG}"));\n'
      '        assert!(!is_public("rustdesk.com/"));\n'
      '        assert!(!is_public("rustdesk.com:21117"));\n'
      '        assert!(!is_public("api.rustdesk.com:21117"));\n'
      '        assert!(!is_public("hello-rustdesk.com"));\n'
      '    }',
      "B3 测试 test_is_public 语义同步", flags=re.S)

# B4 单元测试语义同步（raw TCP 代理：is_public 定制后 admin.rustdesk.com 为非 public）
apply("src/common.rs",
      r'        assert!\(!should_use_tcp_proxy_for_api_url\(\n'
      r'            "https://admin\.rustdesk\.com/api/login",\n'
      r'            "https://admin\.rustdesk\.com"\n'
      r'        \)\);',
      '        // bottle05 定制：is_public 不再按 rustdesk.com 域名判定，admin.rustdesk.com 视为非 public，\n'
      '        // 故此用例目标 URL 与 API URL 主机一致时允许 raw TCP 代理（原官方为 assert!(!...)）\n'
      '        assert!(should_use_tcp_proxy_for_api_url(\n'
      '            "https://admin.rustdesk.com/api/login",\n'
      '            "https://admin.rustdesk.com"\n'
      '        ));',
      "B4 测试 test_should_use_tcp_proxy 语义同步")

# ---------------- C'. 品牌判定名 (src/common.rs) ----------------
apply("src/common.rs",
      r'get_app_name\(\) != "[^"]*"[^\n]*',
      f'get_app_name() != "{BRAND}" // bottle05 定制：品牌判定名',
      f"C' 品牌判定名 -> {BRAND}")

# ---------------- C. 中文文案 (src/lang/cn.rs) ----------------
apply("src/lang/cn.rs",
      r'\("Website", "[^"]*"\),[^\n]*',
      '("Website", "我的博客"), // bottle05 定制',
      "C1 Website -> 我的博客")
apply("src/lang/cn.rs",
      r'\("Slogan_tip", "[^"]*"\),[^\n]*',
      '("Slogan_tip", "Bottle 修改定制！"), // bottle05 定制',
      "C2 Slogan_tip -> Bottle 修改定制！")
apply("src/lang/cn.rs",
      r'\("Privacy Statement", "[^"]*"\),[^\n]*',
      '("Privacy Statement", "官方声明"), // bottle05 定制',
      "C3 Privacy Statement -> 官方声明")
# Build Date: 1.5.5 官方已是 "构建日期"，仅校验
apply("src/lang/cn.rs",
      r'\("Build Date", "构建日期"\)',
      '("Build Date", "构建日期")',
      "C4 Build Date = 构建日期（官方已是目标值）")

# ---------------- D. UI 链接 ----------------
apply("flutter/lib/desktop/pages/desktop_setting_page.dart",
      r"launchUrlString\('https://rustdesk\.com/privacy\.html'\);[^\n]*",
      f"launchUrlString('{BLOG}'); // bottle05 定制：官方声明 -> 我的博客",
      "D1 桌面 About 官方声明 -> 博客")
apply("flutter/lib/desktop/pages/desktop_setting_page.dart",
      r"launchUrlString\('https://rustdesk\.com'\);[^\n]*",
      f"launchUrlString('{BLOG}'); // bottle05 定制：我的博客",
      "D2 桌面 About 我的博客 -> 博客")
apply("flutter/lib/mobile/pages/settings_page.dart",
      r"launchUrlString\('https://rustdesk\.com/privacy\.html'\),[^\n]*",
      f"launchUrlString('{BLOG}'), // bottle05 定制：官方声明 -> 我的博客",
      "D3 移动端 官方声明 -> 博客")
apply("flutter/lib/mobile/pages/settings_page.dart",
      r"const url = 'https://rustdesk\.com/';[^\n]*",
      f"const url = '{BLOG}'; // bottle05 定制：About 官网 -> 我的博客",
      "D4 移动端 About 官网 URL（顶层+弹窗 const）-> 博客", expect=2)
apply("flutter/lib/mobile/pages/settings_page.dart",
      r"Text\('rustdesk\.com',[^\n]*",
      "Text(translate('Website'),",
      "D5 移动端 About 标签 rustdesk.com -> 我的博客(Website)", expect=2)

# ---------------- D2. 设置页默认锁定 ----------------
apply("flutter/lib/desktop/pages/desktop_setting_page.dart",
      r'bool locked = bind\.mainIsInstalled\(\);',
      'bool locked = !isWeb; // 默认锁定(含便携版) bottle05',
      "D2-1 安全页默认锁定 locked = !isWeb")
apply("flutter/lib/desktop/pages/desktop_setting_page.dart",
      r'bool locked = !isWeb && bind\.mainIsInstalled\(\);',
      'bool locked = !isWeb; // 默认锁定(含便携版) bottle05',
      "D2-2 网络页默认锁定 locked = !isWeb")

print("----")
if fails:
    print(f"完成，但有 {fails} 项失败/需人工适配（见上方 [FAIL]）。")
    sys.exit(1)
print("全部配置项应用成功。")
print("E 类功能定制（设置锁定 PIN / Telegram 2FA / BUILD_DATE）为代码级改动，")
print("全新源码树升级时请按 CUSTOM-CONFIG.md 第 E 节手动移植。")
PYEOF
