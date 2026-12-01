#!/usr/bin/env bash
# 给一个版本目录生成基准清单，升级/换包后用 sha256sum -c 校验。
# 用法: tools/make-manifest.sh <版本目录> <输出文件>
# 只哈希关键文件：整份客户端 3.5 G 全哈希意义不大，Script.pvf 和 exe 变了就是换包了。
# 补丁版（客户端不在包内，靠 客户端补丁/ 打在旧版上）也要能出清单。
set -euo pipefail
ver_dir=${1:?用法: make-manifest.sh <版本目录> <输出文件>}
out=${2:?缺少输出文件}
mkdir -p "$(dirname "$out")"
out=$(realpath -m "$out")
cd "$ver_dir"

{
    printf '# 版本目录名: %s\n' "$(basename "$(pwd)")"
    printf '# 生成时间: %s\n' "$(date -Is)"

    if [ -d 地下城与勇士 ]; then
        printf '# 客户端文件数: %s   客户端总字节: %s\n' \
            "$(find 地下城与勇士 -type f | wc -l)" "$(du -sb 地下城与勇士 | cut -f1)"
    else
        printf '# 客户端文件数: 无（补丁版，客户端装在旧版上）\n'
    fi
    printf '# 服务端文件数: %s   服务端总字节: %s\n' \
        "$(find Server-70s3a3 -type f | wc -l)" "$(du -sb Server-70s3a3 | cut -f1)"

    printf '# --- 关键文件 ---\n'
    # 存在一个算一个，缺的跳过：补丁版没有完整客户端
    while IFS= read -r -d '' f; do
        printf '%s  %s\n' "$(sha256sum "$f" | cut -d' ' -f1)" "$f"
    done < <(find . -maxdepth 1 -name launcher-config.json -print0
             find 地下城与勇士 -maxdepth 1 -name DNF70_v50.exe -print0 2>/dev/null || true
             find 地下城与勇士 -maxdepth 1 -name Script.pvf -print0 2>/dev/null || true
             find Server-70s3a3/build/stable -maxdepth 1 \
                  \( -name 'DNF70-Channel-FG.exe' -o -name 'DNF70-Entrance-FG.exe' \
                     -o -name 'DNF70-Dproto.dll' \) -print0 || true
             find Server-70s3a3/data -maxdepth 1 -name 'DNF70-channel-info-CG.etc' -print0 || true
             find 客户端补丁 -type f -print0 2>/dev/null || true)

    # 上游更新说明只作参考，逐行注释掉：不注释的话 sha256sum -c 会把它当成
    # 格式错误的校验行并打警告（实测 30 行）。顺便去掉 BOM 和 CRLF。
    note=$(find . -maxdepth 1 -name '本次更新-*.txt' -print -quit)
    if [ -n "$note" ]; then
        printf '# --- 上游更新说明（%s，仅参考）---\n' "$(basename "$note")"
        sed -e '1s/^\xef\xbb\xbf//' -e 's/\r$//' -e 's/^/# /' -e 's/^# $/#/' "$note"
    fi
} > "$out"
echo "已写入 $out"
