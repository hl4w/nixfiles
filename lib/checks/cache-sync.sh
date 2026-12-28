#!/usr/bin/env bash
# 清单一致性校验：lib/cache.nix（唯一事实来源）vs 四份副本
#   - scripts/setup-disk.sh    / scripts/setup-disk_cn.sh 的降级 heredoc（nix.conf 正文）
#   - scripts/lib/nix-cache.sh / scripts/lib/nix-cache_cn.sh 的静态清单变量
#
# 为什么比较"语义"而不是字节：
#   各副本的排版（缩进、tab、换行、空行、注释、引号风格、续行）允许不同，但**取值必须逐项
#   一致** —— 公钥错一个字符签名校验就全挂，镜像少一个就少一条加速路径。所以这里解析成
#   token 列表再比，顺序仍然参与比较（顺序决定同 priority 时的命中顺序）。
#
# 两类来源、两种解析方式（共用同一套比较逻辑）：
#   1. heredoc 块：取 << 'NIXEOF' 到行首 NIXEOF 之间的正文，按 nix.conf 的 `键 = 值` 解析
#   2. shell 变量：取 NIX_CACHE_SUBSTITUTORS / NIX_CACHE_TRUSTED_PUBLIC_KEYS 的赋值
#      支持的写法：VAR="..." / VAR='...' / VAR=...，可用行尾反斜杠续行；引号外的行尾 # 注释会被剥掉
#      必须报错（绝不放行）的写法：变量缺失/改名、重复定义、引号未闭合、取值为空
#
# 不支持 heredoc 续行（nix.conf 本身没有反斜杠续行语法）；同一键/变量写两次会被单独报错，
# 因为 nix.conf 是后者覆盖前者、shell 是后者覆盖前者，多半是同步时漏删。
#
# 由 lib/checks/cache-sync.nix 调用：期望值从 lib/cache.nix 通过参数传入，
# 本脚本不解析 Nix，只解析 shell 侧的副本。
set -uo pipefail

ROOT=""
EXPECTED_SUB=()
EXPECTED_KEYS=()
HEREDOC_FILES=(scripts/setup-disk.sh scripts/setup-disk_cn.sh)
LIB_FILES=(scripts/lib/nix-cache.sh scripts/lib/nix-cache_cn.sh)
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

# ------------------------------------------------------------
# 来源类型 1：heredoc（setup-disk 的降级块）
# ------------------------------------------------------------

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

# ------------------------------------------------------------
# 来源类型 2：shell 变量（scripts/lib/nix-cache*.sh）
# ------------------------------------------------------------

lib_occurrences() { # $1=文件 $2=变量
    grep -cE "^[[:space:]]*$2[[:space:]]*=" "$1" 2>/dev/null || true
}

# 打印赋值右侧（行尾反斜杠续行已拼接）；变量不存在时输出为空
lib_raw_value() { # $1=文件 $2=变量
    awk -v var="$2" '
        BEGIN { pat = "^[[:space:]]*" var "[[:space:]]*=" }
        !found && $0 ~ pat {
            found = 1
            rhs = $0
            sub(pat, "", rhs)
            while (rhs ~ /\\[[:space:]]*$/) {
                sub(/\\[[:space:]]*$/, "", rhs)
                if ((getline nxt) > 0) rhs = rhs " " nxt; else break
            }
            print rhs
            exit
        }
    ' "$1"
}

# 输出 token 列表（每行一个）；任何"取不到"的情形都写到 stderr 并返回 1，绝不静默返回空
lib_tokens() { # $1=文件 $2=变量
    local file=$1 var=$2 raw occ
    occ=$(lib_occurrences "$file" "$var")
    if [ "${occ:-0}" -eq 0 ]; then
        echo "缺少变量 $var（被删除或改名了？）" >&2
        return 1
    fi
    if [ "${occ:-0}" -gt 1 ]; then
        echo "变量 $var 定义了 $occ 次（后一次会覆盖前一次，多余的那行会静默失效）" >&2
        return 1
    fi
    raw=$(lib_raw_value "$file" "$var")
    # 引号外的行尾注释：先剥掉（清单里不会出现 #，URL 与公钥都不含该字符）
    raw=$(printf '%s\n' "$raw" | sed -E 's/[[:space:]]+#.*$//' | sed -E 's/[[:space:]]+$//')
    case "$raw" in
        \"*\") raw=${raw#\"}; raw=${raw%\"} ;;
        \'*\') raw=${raw#\'}; raw=${raw%\'} ;;
        \"*|\'*)
            echo "变量 $var 的引号未闭合（跨行请用行尾反斜杠续行，不要把值拆到下一行）" >&2
            return 1 ;;
        *) : ;;
    esac
    if [ -z "$(printf '%s' "$raw" | tr -d '[:space:]')" ]; then
        echo "变量 $var 取值为空" >&2
        return 1
    fi
    printf '%s\n' "$raw" | tr -s '[:space:]' '\n' | sed '/^$/d'
}

# ------------------------------------------------------------
# 共用比较逻辑
# ------------------------------------------------------------

# 逐项比较；实际值从 stdin 读（每行一个 token）
compare_tokens() { # $1=文件 $2=标签 ${@:3}=期望值
    local file=$1 label=$2
    shift 2
    local -a exp=("$@")
    local -a got=()
    mapfile -t got || true

    local i ok=1
    if [ "${#exp[@]}" -ne "${#got[@]}" ]; then ok=0; fi
    if [ "$ok" -eq 1 ]; then
        for i in "${!exp[@]}"; do
            if [ "${exp[$i]}" != "${got[$i]}" ]; then ok=0; break; fi
        done
    fi
    if [ "$ok" -eq 1 ]; then
        echo "ok    $file: $label（${#got[@]} 项）"
        return 0
    fi

    fail "$file: $label 不一致（期望 ${#exp[@]} 项，实际 ${#got[@]} 项）"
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

# heredoc 版：先按键抽 token（含重复键检测），再交给 compare_tokens
compare_field() { # $1=文件 $2=正文 $3=键 ${@:4}=期望值
    local file=$1 body=$2 field=$3
    shift 3
    local occ
    occ=$(field_occurrences "$body" "$field")
    if [ "$occ" -gt 1 ]; then
        fail "$file: 键 $field 出现 $occ 次（nix.conf 是后者覆盖前者，多余的那行会静默失效）"
    fi
    if [ "$occ" -eq 0 ]; then
        fail "$file: 缺少键 $field"
        return 1
    fi
    # 用进程替换而不是管道：管道右侧在子 shell 里跑，fail 设的 FAILED 会丢掉，
    # 结果就是打印了 FAIL 却仍然 exit 0 —— 正是"静默通过"的一种变体
    compare_tokens "$file" "$field" "$@" < <(field_tokens "$body" "$field")
}

# shell 变量版：先抽 token（变量缺失/重复/引号/空值都会明确报错），再交给 compare_tokens
compare_lib_var() { # $1=标签（相对路径，用于报错） $2=实际路径 $3=变量 ${@:4}=期望值
    local label=$1 file=$2 var=$3
    shift 3
    local tokens msg
    if ! tokens=$(lib_tokens "$file" "$var" 2>/dev/null); then
        msg=$(lib_tokens "$file" "$var" 2>&1 >/dev/null)
        fail "$label: 无法从 $var 取值（${msg:-原因未知}）"
        return 1
    fi
    compare_tokens "$label" "$var" "$@" <<< "$tokens"
}

# ------------------------------------------------------------
# 主循环
# ------------------------------------------------------------
for f in "${HEREDOC_FILES[@]}"; do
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

for f in "${LIB_FILES[@]}"; do
    path="$ROOT/$f"
    echo "==> $f"
    if [ ! -f "$path" ]; then
        fail "$f: 文件不存在（期望位于仓库根目录下）"
        continue
    fi
    compare_lib_var "$f" "$path" NIX_CACHE_SUBSTITUTORS "${EXPECTED_SUB[@]}"
    compare_lib_var "$f" "$path" NIX_CACHE_TRUSTED_PUBLIC_KEYS "${EXPECTED_KEYS[@]}"
done

echo
if [ "$FAILED" -eq 0 ]; then
    echo "cache-sync: 五处副本一致（lib/cache.nix == ${HEREDOC_FILES[*]} ${LIB_FILES[*]}）"
    exit 0
fi
echo "cache-sync: 清单不一致 —— 请把 lib/cache.nix 的取值同步到上面报出的文件/键"
exit 1
