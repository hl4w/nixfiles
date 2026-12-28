#!/usr/bin/env bash
# 清单一致性校验：lib/cache.nix（唯一事实来源）vs 两个安装脚本的降级 heredoc
#
# 为什么比较"语义"而不是字节：
#   三处副本的排版（缩进、tab、换行、空行、注释）允许不同，但**取值必须逐项一致** ——
#   公钥错一个字符签名校验就全挂，镜像少一个就少一条加速路径。所以这里解析成
#   token 列表再比，顺序仍然参与比较（顺序决定同 priority 时的命中顺序）。
#
# 支持的排版差异：缩进、tab 与多空格、空行、行尾注释、值在键所在行内任意换行形式。
# 不支持续行（nix.conf 本身没有反斜杠续行语法）；同一键写两次会被单独报错，
# 因为 nix.conf 是后者覆盖前者，多半是同步时漏删。
#
# 由 lib/checks/cache-sync.nix 调用：期望值从 lib/cache.nix 通过参数传入，
# 本脚本不解析 Nix，只解析脚本里的 nix.conf heredoc。
set -uo pipefail

ROOT=""
EXPECTED_SUB=()
EXPECTED_KEYS=()
FILES=(scripts/setup-disk.sh scripts/setup-disk_en.sh)
FAILED=0

fail() { echo "FAIL  $*"; FAILED=1; }

while [ $# -gt 0 ]; do
    case "$1" in
        --root)         ROOT=$2; shift 2 ;;
        --substituter)  EXPECTED_SUB+=("$2"); shift 2 ;;
        --key)          EXPECTED_KEYS+=("$2"); shift 2 ;;
        *) echo "cache-sync: 未知参数 $1" >&2; exit 2 ;;
    esac
done

if [ -z "$ROOT" ]; then echo "cache-sync: 缺少 --root" >&2; exit 2; fi
if [ "${#EXPECTED_SUB[@]}" -eq 0 ] || [ "${#EXPECTED_KEYS[@]}" -eq 0 ]; then
    echo "cache-sync: 需要至少一个 --substituter 与 --key" >&2; exit 2
fi

# 取出 << 'NIXEOF' ... 行首 NIXEOF 之间的内容（即降级写的 nix.conf 正文）
heredoc_body() {
    awk '
        /<< .NIXEOF.$/ { inside = 1; next }
        inside && /^NIXEOF$/ { inside = 0; next }
        inside { print }
    ' "$1"
}

# 解析一个键的取值：每行一个 token；去掉行尾注释；tab/多空格/空行都归一
field_tokens() { # $1=正文 $2=键
    printf '%s\n' "$1" \
        | sed -E "s/#.*$//" \
        | grep -E "^[[:space:]]*$2[[:space:]]*=" \
        | sed -E "s/^[[:space:]]*$2[[:space:]]*=//" \
        | tr -s '[:space:]' '\n' \
        | sed '/^$/d'
}

field_occurrences() { # $1=正文 $2=键
    printf '%s\n' "$1" | sed -E 's/#.*$//' | grep -cE "^[[:space:]]*$2[[:space:]]*=" || true
}

# 逐项比较；不一致时指出位置、缺项、多项
compare_field() { # $1=文件 $2=正文 $3=键 ${@:4}=期望值
    local file=$1 body=$2 field=$3
    shift 3
    local -a exp=("$@")
    local -a got=()
    mapfile -t got < <(field_tokens "$body" "$field") || true

    local occ
    occ=$(field_occurrences "$body" "$field")
    if [ "$occ" -gt 1 ]; then
        fail "$file: 键 $field 出现 $occ 次（nix.conf 是后者覆盖前者，多余的那行会静默失效）"
    fi
    if [ "$occ" -eq 0 ]; then
        fail "$file: 缺少键 $field"
        return 1
    fi

    local i ok=1
    if [ "${#exp[@]}" -ne "${#got[@]}" ]; then ok=0; fi
    if [ "$ok" -eq 1 ]; then
        for i in "${!exp[@]}"; do
            if [ "${exp[$i]}" != "${got[$i]}" ]; then ok=0; break; fi
        done
    fi
    if [ "$ok" -eq 1 ]; then
        echo "ok    $file: $field（${#got[@]} 项）"
        return 0
    fi

    fail "$file: $field 不一致（期望 ${#exp[@]} 项，实际 ${#got[@]} 项）"
    local n=${#exp[@]}
    if [ "${#got[@]}" -gt "$n" ]; then n=${#got[@]}; fi
    for ((i = 0; i < n; i++)); do
        local e=${exp[$i]:-<无>}
        local g=${got[$i]:-<无>}
        if [ "$e" != "$g" ]; then
            echo "      第 $((i + 1)) 项：期望 $e"
            echo "                  实际 $g"
        fi
    done
    # 集合差：即使顺序问题已报，仍明确指出缺谁/多谁
    local item
    for item in "${exp[@]}"; do
        printf '%s\n' "${got[@]}" | grep -qxF -- "$item" || echo "      缺少：$item"
    done
    for item in "${got[@]}"; do
        printf '%s\n' "${exp[@]}" | grep -qxF -- "$item" || echo "      多出：$item"
    done
    return 1
}

for f in "${FILES[@]}"; do
    path="$ROOT/$f"
    echo "==> $f"
    if [ ! -f "$path" ]; then
        fail "$f: 文件不存在（期望位于仓库根目录下）"
        continue
    fi
    body=$(heredoc_body "$path")
    if [ -z "$body" ]; then
        fail "$f: 未找到 << 'NIXEOF' 降级块（被删除或改了结束标记）"
        continue
    fi
    compare_field "$f" "$body" substituters "${EXPECTED_SUB[@]}"
    compare_field "$f" "$body" trusted-public-keys "${EXPECTED_KEYS[@]}"
done

echo
if [ "$FAILED" -eq 0 ]; then
    echo "cache-sync: 三处副本一致（lib/cache.nix == ${FILES[*]}）"
    exit 0
fi
echo "cache-sync: 清单不一致 —— 请把 lib/cache.nix 的取值同步到上面报出的文件/键"
exit 1
