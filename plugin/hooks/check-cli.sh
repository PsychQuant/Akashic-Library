#!/bin/bash -p
# akashic-mcp plugin 的 SessionStart 檢查：`akashic` CLI 在不在、契約夠不夠新、是否落後原始碼（#775）。
#
# 移植自 safari-browser plugin 的 hooks/check-cli.sh（safari-browser#278 之後的版本），不同的地方：
#
#   1. 契約比對。akashic-fetch-fulltext SKILL 第 0 步要求 `akashic fulltext contract` 印出的版本 ≥ N。那個 N 只寫在
#      SKILL 裡（同一件事只能有一份描述），這裡從 SKILL 抽出來比，不另寫一份；抽不到就說出來、不當成通過。
#      這一項不需要原始碼 checkout，所有人都會跑到。
#   2. 落後的基準是 `origin/main`（上次 fetch 時的狀態，不連網），沒有這個 ref 才用 checkout 的 HEAD。Akashic 的工作在
#      worktree 與 PR 上進行，主 checkout 不常 pull——拿 HEAD 當尺會系統性地少報落後（#775 診斷時本機主 checkout
#      落後 origin/main 308 個 commit）。
#   3. CLI 從 PATH 找（skill 呼叫的是 PATH 上的 `akashic`），沒有才看 `$HOME/bin/akashic`。原始碼目錄是
#      `$AKASHIC_SOURCE_DIR`，預設 `$HOME/Developer/Akashic-Library`。
#   4. 落後與否先看內容，再看祖先關係（見下）。這個 repo 用 squash merge，從 PR branch 建的 binary 永遠不會是 main 的
#      祖先，只看祖先關係比不出來。
#
# Akashic CLI 沒有發布版（#633），所以「落後」只能跟原始碼比，不能跟 release 比。
#
# 怎麼判定落後。建置時的 commit 由 `akashic --version` 說出（`scripts/stamp-version.sh` 在建置期間寫入，裸的
# `<hash>[-dirty]`）。「package 原始碼」是 COMPILED_PATHS 那四個路徑；`Sources` 也含 akashic-mcp、App、guards 等不進 CLI
# 的 target，所以會過報——訊息因此寫「動到 package 原始碼」，不說「CLI 的程式碼」。
#   · 這次建置與基準的 package 原始碼內容相同 → 最新。squash 合併之後就是這樣（基準多了一個 squash commit，內容早就
#     在建置裡）；基準改了又改回來也是。
#   · 內容不同、建置是基準的祖先 → 落後，印基準上在它之後動到 package 原始碼的 commit 數。
#   · 內容不同、基準是建置的祖先（建置比基準新，例如還沒合併的分支）→ 最新。
#   · 兩者分岔（squash 合併的 repo 裡，從 PR 分支建的 binary 都是這樣）：基準上「不在這次建置歷史裡」的 commit，有沒有
#     哪一個在那些內容不同的檔上與它的任何一個 parent 不同。有 → 落後；沒有 → 不同之處是建置自己的改動，最新。
#     看的是每一個 commit 各自動過什麼，不是共同祖先到基準的淨差異：PR 被 squash 合併之後又在基準上被 revert，淨差異
#     是空的，而 binary 裝的是基準已經撤掉的程式碼（verify r2）。
#   · checkout 裡沒有那個 commit、兩者沒有共同的歷史（shallow clone 也會這樣）、git 讀不出來 → 說明原因，改比檔案時間
#     （binary 的修改時間 vs 基準上最後一個動到 package 原始碼的 commit）。沒有戳記的建置（印 `unknown`）也比檔案時間。
#   · `--version` 回 64（比 #775 舊的 CLI）而基準上已經有 BuildVersion.swift → 必定落後；基準上還沒有 → 比檔案時間。
#   已知的界線：分岔時以檔為單位比，會過報——基準上有 commit 動過某個檔（即使後來改回去），而分支自己也改了那個檔，
#   就報落後；分支的前半被 squash 合併之後又改了同一個檔，也是這樣。訊息裡的數字是「動過那些檔的 commit」，同樣會多算。
#   分岔時的比對成本沒有上限：兩份 commit 清單（基準上不在建置歷史裡的、動過那些檔的）在 bash 裡逐一比對，成本是兩者
#   長度的乘積。2026-11-11 實測（這支 hook 的條件：C locale、/bin/bash 3.2，兩份清單沒有交集的最壞情形，迴圈的 CPU
#   時間）：各 1,500 個約 0.4 秒、各 5,000 個約 4 秒、各 12,000 個約 22 秒；兩份各約 12,500–14,000 個時，光是這段迴圈
#   就會撞上 hooks.json 的上限，那時的輸出見下方「被那個上限砍掉時」。這個 repo 目前最壞約 0.3 秒（#793）。
#
# 每個 session 開始時都會跑（plugin 是全域的），輸出進的是模型的 context，所以：
#   · 不連網、不自動安裝、不覆蓋現有的 binary；提示寫明要不要重建由使用者決定。
#   · 兩次探測各有約 4 秒上限，`--version` 逾時就不再探契約；原始碼目錄是 partial clone 時另有一次確認 git 的實測（見
#     lazy_fetch_check，同樣約 4 秒上限），所以最壞是三段等待相加；整支 hook 在 hooks.json 另有上限。被那個上限砍掉時，
#     已經寫出的行留著、後面的判定沒有印：砍在 `--version` 探測期間時一行都沒有，砍在之後時只剩 ✓ 那一行，看起來與
#     最新相同。探測的暫存檔都在 `mktemp -d` 建的私有目錄裡，探測結束時先停探測的 process group、再整個刪掉。SIGKILL
#     送給 hook 的整個 process group 時 EXIT trap 不會跑，收尾的是組內的計時器：第 8 秒時跑探測的子 shell 已經不在，就刪掉
#     整個目錄（#791）。目錄仍可能留在 TMPDIR，已知的情形有：子 shell 在停組之後、刪目錄之前被砍；在 `mktemp -d` 之後、
#     計時器起來之前被砍；在計時器檢查之後才死；它的 PID 被重用；計時器自己被砍；刪目錄時計時器正好建出標記；
#     TMPDIR 變成不可寫。留下的只會是那個
#     私有目錄，裡面最多是輸出檔與標記檔。確認 git 的實測另有一個私有目錄（`akashic-check-git.*`），由那個子 shell 的
#     EXIT trap 刪掉；它沒有計時器，SIGKILL 落在實測期間時，那個目錄與裡面的兩個測試 repo 會留在 TMPDIR；
#     那支 git 若卡住，它與跑實測的子 shell（自己一個 process group）也會留著，沒有時限。Claude Code 怎麼處理被砍的 hook 已經寫出的輸出，沒有驗證（verify r3、r4 實測）。
#   · 任何失敗都 exit 0、不寫 stderr。
#   · 不吃繼承的環境：`bash -p`（不讀 `BASH_ENV`、不匯入環境裡的函式、不吃 `SHELLOPTS`），清掉所有 `GIT_*`（`GIT_DIR` 會把
#     git 帶到別的 repo），`PATH` 只看以絕對路徑寫的項目，內部用的工具只從 /usr/bin、/bin 找。PATH 上以絕對路徑寫的
#     目錄（包括 direnv 之類加進去的專案目錄）裡的 `git`、`akashic` 仍然會被執行——那是使用者自己的 PATH。
#   · git 只呼叫 rev-parse、merge-base、rev-list、diff-tree、cat-file（加上判斷 partial clone 的 `config --get`、
#     `config --get-regexp`，以及在私有暫存目錄裡確認 git 理不理 `GIT_NO_LAZY_FETCH` 的 `init`、`config`、`cat-file`），
#     不用 `git log`、`git diff`：
#     `log.showSignature`、`diff.external`、`diff.trustExitCode` 不會讓 gpg 或外部 diff 被執行。只挑子命令不夠：
#     `diff-tree` 會執行 `core.fsmonitor` 設定的程式，所以每次呼叫另外關掉它（見 GIT_SAFE）。這是逐項關的，不是
#     「這類設定都讀不到」的保證。
#   · 不連網：hook 自己不 fetch。partial clone 讀歷史時缺物件，git 會自己去抓；擋它的是 `GIT_NO_LAZY_FETCH`。這個變數
#     v2.45.0 起才有，修補 CVE-2024-32465 的安全更新版（v2.39.4、v2.39.5、v2.43.4、v2.44.1 等）也認得，更舊的 git 不認得。
#     所以原始碼目錄是 partial clone（`extensions.partialClone`，或某個 `remote.<名字>.promisor` 是 true，或設了某個
#     `remote.<名字>.partialclonefilter`；git 把後兩種的遠端都當成 promisor）時，hook 先在
#     自己的暫存目錄裡實測 PATH 上的 git 理不理這個變數（見 lazy_fetch_check，不連網）；不理或測不出來時不讀歷史、
#     說出原因（#790）。一般的（完整的）clone 不做這個測試，也不受影響。
#   · 不印 commit subject：那是別人寫的字（squash 時就是 PR 標題），只印 hash 與日期。
#
# 這支是 shell 而不是 Swift：它要判斷的就是 `akashic` binary 本身（不存在、過舊、卡住），判斷者不能住在被判斷的 binary
# 裡（`.claude/rules/swift-is-the-implementation-language.md` 例外 1）。行為測試在 Tests/AkashicCLITests/CheckCLIHookTests.swift。（這兩個是 repo 內的檔，plugin 安裝處讀不到。）

# 整支在 C locale 下跑：字元範圍（`[A-Za-z0-9]`）只認 ASCII；中文訊息照位元組原樣印出。
# 變數仍一律寫成 ${名字}，不寫 $名字：UTF-8 locale 下 bash 會把緊接在後面的全形標點當成名字的一部分（`$HAVE，` 被讀成
# 變數 `HAVE，`），印出半個字元。第一版就是這樣，測試跑在 C locale 而沒抓到，實機第一次跑整排亂碼（#775）。
export LC_ALL=C

# 不吃繼承的 GIT_*：`GIT_DIR`、`GIT_WORK_TREE` 會把下面的 git 帶到別的 repo（`-C` 蓋不掉），`GIT_EXTERNAL_DIFF`、
# `GIT_EXEC_PATH` 會讓它執行別的程式。之後才設自己要的三個——不連網（partial clone 的 rev-list 會在缺物件時去 fetch；
# 不理這個變數的 git 遇到 partial clone 時另外擋，見檔頭與 lazy_fetch_check，#790）、不跳帳密提示、不寫 index 的鎖。
for inherited in "${!GIT_@}"; do unset "${inherited}"; done
export GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 GIT_OPTIONAL_LOCKS=0

# `PATH` 只看絕對路徑的項目：`.`、空項與相對路徑指的是當前目錄（專案目錄），那裡的 `git`、`akashic` 不該在開 session 時
# 被執行。使用者的 PATH 只用來找 akashic 與 git；其餘工具（mktemp、stat、date、dirname…）只從系統目錄找。
# 這一段要在第一個外部命令之前：下面算 PLUGIN_ROOT 的預設值就會呼叫 dirname。
USER_PATH=""
rest="${PATH}:"
while [[ -n "${rest}" ]]; do
    entry="${rest%%:*}"
    rest="${rest#*:}"
    [[ "${entry}" == /* ]] && USER_PATH="${USER_PATH:+${USER_PATH}:}${entry}"
done
export PATH="/usr/bin:/bin"

SOURCE_DIR="${AKASHIC_SOURCE_DIR:-${HOME}/Developer/Akashic-Library}"
# 會被編進 binary 的路徑。scripts/stamp-version.sh 有逐字相同的一行（StampVersionTests 比對）。
COMPILED_PATHS=(Sources Package.swift Package.resolved repos/biblatex-apa-swift)
VERSION_FILE="Sources/akashic/BuildVersion.swift"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
SKILL_FILE="${PLUGIN_ROOT}/skills/akashic-fetch-fulltext/SKILL.md"
STEP0_NEEDLE='"${v#fulltext-contract }" -ge '

# 在使用者的 PATH 上找一個命令，印出它的絕對路徑；找不到就不印
find_on_user_path() {
    local found
    found=$(PATH="${USER_PATH:-/usr/bin:/bin}" command -v "$1" 2>/dev/null) || return 1
    [[ "${found}" == /* && -x "${found}" && ! -d "${found}" ]] || return 1
    printf '%s' "${found}"
}

GIT=$(find_on_user_path git)
# 每一次 git 呼叫都帶的選項：
#   · `-c core.fsmonitor=false`：`diff-tree` 會讀 index，讀 index 會執行 `core.fsmonitor` 設定的程式（寫在 repo 或全域
#     設定都算；2026-11-10 實測，rev-parse、rev-list、merge-base、cat-file 不會）。
#   · `-c core.quotePath=false`：檔名裡的非 ASCII 字元原樣印，只有引號、反斜線、控制字元才會被加引號。
#   · `--no-replace-objects`：replace ref 會讓 git 讀到被換過的歷史；戳記是真的 commit，照真的歷史比。
#     `.git/info/grafts` 不受這個選項管：有 grafts 時比的是接過的歷史，落後可能被判成最新（verify r3 實測）。grafts 是
#     這個 checkout 的本機狀態，別人的 commit 帶不進來，所以只寫成界線。
GIT_SAFE=(--no-replace-objects -c core.fsmonitor=false -c core.quotePath=false)
# 原始碼 repo 的 git
sgit() { "${GIT}" "${GIT_SAFE[@]}" -C "${SOURCE_TOP}" "$@" 2>/dev/null; }

# 探測的暫存檔與 process group，不論探測怎麼結束都要清掉。`probe` 在 $(...) 子 shell 裡跑，子 shell 不繼承之後才設的
# 變數值、也不繼承 trap，所以它自己裝這個清理。
PROBE_DIR=""
PROBE_PID=""
# 先停整組、再刪目錄：目錄的名字釋出之前計時器已經停了，不會照舊路徑寫東西（#791 verify r1）。代價是這支子 shell
# 在兩步之間被砍時目錄留下（檔頭列的殘留情形之一）。`kill -KILL` 對組裡的程序不是同步的，所以計時器建標記時用
# `mkdir`（見 probe），不靠這個順序擋寫穿。
probe_cleanup() {
    [[ -n "${PROBE_PID}" ]] && kill -KILL -- "-${PROBE_PID}" 2>/dev/null
    [[ -n "${PROBE_DIR}" ]] && rm -rf -- "${PROBE_DIR}"
    PROBE_PID=""
    PROBE_DIR=""
}

# 執行 `$CLI <參數>`，成功時印它的第一行輸出。回傳值：
#     0    成功
#     64   CLI 回 64（ArgumentParser 的用法錯誤：不認得這個旗標或子命令）
#     124  逾時（約 4 秒）
#     125  hook 建不出探測用的暫存目錄或輸出檔（`mktemp -d` 失敗，或目錄建好了而輸出檔建不出來，例如 TMPDIR 長到
#          目錄還在 PATH_MAX 內而 `/out` 超過），CLI 沒有被執行（#791）
#     其他 CLI 的結束碼（CLI 自己回 124 或 125 時改成 1，不與逾時、建不出暫存目錄混淆）
# 暫存檔（輸出檔 out 與逾時標記 tmo）都在 `mktemp -d` 建的私有目錄（0700）裡：別的使用者無法在裡面預放檔案。
# 標記的名字不比 out 長：out 建得出來，標記的路徑就不會超過 PATH_MAX。先前叫 timeout，TMPDIR 的實際路徑在 macOS 上
# 991–994 位元組（Linux 4063–4066）時 out 建得出來而標記建不出來，計時器收掉 CLI 的那一次被報成結束碼 137（#818 第 5 項）。
# 前提是別人不能改名 TMPDIR 裡的項目：每個使用者私有的 TMPDIR（macOS 的預設），或 sticky 的 /tmp。TMPDIR 設成別人可寫、
# 沒有 sticky bit 的目錄時，目錄本身可以被換掉（舊設計也一樣）。
# 探測自己一個 process group（job control），子行程跟著一起停；逾時先 TERM，半秒後 KILL。逾時只由下面的迴圈判定。
# group 裡另有一個 8 秒的計時器（KILL 整組）：自己一個 group 之後，送給 hook 本身 group 的 SIGKILL 碰不到它，
# hook 被砍掉時由它收尾：跑探測的子 shell（`bash -p -c` 那支小 shell 的 `$PPID`，計時器的 `( … )` 沿用同一個值）已經
# 不在，就刪掉整個目錄（輸出檔在裡面）；還在就留下標記檔再收掉整組，不碰輸出檔。標記以 `mkdir` 建：路徑上已經有
# 任何東西（檔案、目錄、FIFO、裝置、symlink，不論指向是否存在）就失敗，不開也不跟隨，計時器照樣收掉整組（#791 verify
# r1、r2：noclobber 只擋一般檔案，標記路徑上的 FIFO 會讓它卡在開檔）。CLI 只拿到 `PROBE_TIMED_OUT`，`PROBE_DIR` 只給計時器。
# 分類時「標記在不在」與計時器用同一個定義：路徑上有任何東西就算，dangling symlink 也算（`-e` 會跟著 symlink 走，
# dangling 時為假，所以另外看 `-L`；#818 第 6 項）。
# 結束碼 0 一律讀輸出——CLI 剛好在
# 第 8 秒前回答、計時器已經留了標記時，答案仍在；標記只決定非 0 的結束碼算不算逾時，迴圈慢到讓計時器先動手（系統很忙）
# 時靠它判斷，不從結束碼或經過的時間去猜：CLI 自己被別的來源 SIGKILL（137，例如原地覆寫過的已簽章 binary）不是逾時。
# CLI 用使用者的 PATH 執行（只含絕對路徑的那一份）：PATH 上的 `akashic` 可以是一支包裝腳本，用裸名呼叫使用者 PATH 上
# 的另一個程式；把 hook 自己收窄過的 PATH 傳給它，它就找不到那個程式，而 skill 實際呼叫它時找得到（verify r2）。
# 計時器因此用 /bin/sleep，不從那份 PATH 找。
# 包住計時器與 CLI 的那個小 shell 指名 /bin/bash，不寫 /bin/sh：macOS 的 /bin/sh 依 /private/var/select/sh 轉交給 bash、
# dash 或 zsh，dash 不認得 `-p`，每一次探測都會以結束碼 2 失敗（verify r3）。`-p` 不能省：環境裡匯入的函式會蓋掉 `kill`。
# 只讀前 4 KiB：答案是一行。呼叫時要丟掉 stderr——bash 會在那裡報告它 kill 掉的 job。
probe() {
    local waited=0 grace=0 rc=0
    trap probe_cleanup EXIT
    trap 'exit 1' INT TERM HUP
    PROBE_DIR=$(mktemp -d "${TMPDIR:-/tmp}/akashic-check-cli.XXXXXX" 2>/dev/null) || { PROBE_DIR=""; return 125; }
    # 輸出檔建不出來（例如路徑超過 PATH_MAX）也是 hook 自己的問題：不讓背景 job 的重導向失敗混進 CLI 的結束碼（#791 verify r2）
    { : > "${PROBE_DIR}/out"; } 2>/dev/null || { rm -rf -- "${PROBE_DIR}"; PROBE_DIR=""; return 125; }
    set -m
    PROBE_TIMED_OUT="${PROBE_DIR}/tmo" PROBE_DIR="${PROBE_DIR}" \
        PATH="${USER_PATH:-/usr/bin:/bin}" \
        /bin/bash -p -c '(/bin/sleep 8
                          if kill -0 "${PPID}" 2>/dev/null; then /bin/mkdir -- "${PROBE_TIMED_OUT}"; else /bin/rm -rf -- "${PROBE_DIR}"; fi
                          kill -KILL 0) & unset PROBE_DIR; exec "$0" "$@"' "${CLI}" "$@" \
        >"${PROBE_DIR}/out" 2>/dev/null </dev/null &
    PROBE_PID=$!
    set +m
    while kill -0 "${PROBE_PID}" 2>/dev/null; do
        if (( waited >= 30 )); then
            kill -TERM -- "-${PROBE_PID}" 2>/dev/null
            while kill -0 "${PROBE_PID}" 2>/dev/null && (( grace < 5 )); do
                sleep 0.1
                grace=$((grace + 1))
            done
            kill -KILL -- "-${PROBE_PID}" 2>/dev/null
            wait "${PROBE_PID}" 2>/dev/null
            probe_cleanup
            return 124
        fi
        sleep 0.1
        waited=$((waited + 1))
    done
    wait "${PROBE_PID}"
    rc=$?
    if (( rc == 0 )); then
        head -c 4096 "${PROBE_DIR}/out" | head -n 1
    elif [[ -e "${PROBE_DIR}/tmo" || -L "${PROBE_DIR}/tmo" ]]; then
        rc=124
    elif (( rc == 124 || rc == 125 )); then
        rc=1
    fi
    probe_cleanup
    return "${rc}"
}

# #790：PATH 上的 git 理不理 GIT_NO_LAZY_FETCH，實際跑一次看，不看版號：這個變數 v2.45.0 起才有（同時有 `--no-lazy-fetch`），
# 而修補 CVE-2024-32465 的安全更新版（v2.39.4、v2.39.5、v2.43.4、v2.44.1 等）在 promisor-remote.c 認得它、卻沒有那個選項，
# 所以問 `git --no-lazy-fetch version` 會把這些有修補的 git 也擋掉（Ubuntu 24.04 的 2.43.0-1ubuntu7.5 就是這樣）。
# 做法：在私有的暫存目錄（`mktemp -d`，0700）裡建一個 partial clone 設定的空 repo，promisor 遠端是同一個目錄裡的本機 bare
# repo，`remote.origin.uploadpack` 換成只留下標記、以 1 結束的命令，再帶著 GIT_NO_LAZY_FETCH 讀一個不存在的物件：git 去抓
# 就會執行那個命令、留下標記。不連網（遠端是本機路徑，upload-pack 也不是 git 的）。HOME、XDG_CONFIG_HOME 指到暫存目錄、
# 不讀全域與系統設定：只用這個 repo 自己的設定（使用者的 `url.<…>.insteadOf` 之類會改寫遠端），也什麼都不寫到別處。
# 整段在自己的 process group 裡跑，約 4 秒內沒結束就整組收掉。印 honours（理）、ignores（不理），或查不出來的原因
# （mktemp、setup、timeout）；呼叫端把查不出來當成不理（多擋，不連網）。在 $(...) 子 shell 裡跑，自己裝清理。
LF_DIR=""
LF_PID=""
lazy_fetch_cleanup() {
    [[ -n "${LF_PID}" ]] && kill -KILL -- "-${LF_PID}" 2>/dev/null
    [[ -n "${LF_DIR}" ]] && rm -rf -- "${LF_DIR}"
    LF_PID=""
    LF_DIR=""
}
lgit() { HOME="${LF_DIR}" XDG_CONFIG_HOME="${LF_DIR}" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
         "${GIT}" "$@" </dev/null >/dev/null 2>&1; }
lazy_fetch_try() {
    local r="${LF_DIR}/repo"
    lgit init -q --bare "${LF_DIR}/remote.git" && lgit init -q "${r}" \
        && lgit -C "${r}" config core.repositoryformatversion 1 \
        && lgit -C "${r}" config extensions.partialClone origin \
        && lgit -C "${r}" config remote.origin.url "${LF_DIR}/remote.git" \
        && lgit -C "${r}" config remote.origin.promisor true \
        && lgit -C "${r}" config remote.origin.uploadpack ': > "${AKASHIC_LAZY_FETCH_MARKER}"; exit 1;' || exit 1
    # 物件不存在，cat-file 一定失敗；要看的只有標記
    AKASHIC_LAZY_FETCH_MARKER="${LF_DIR}/fetched" GIT_NO_LAZY_FETCH=1 \
        lgit -c protocol.file.allow=always -C "${r}" cat-file -e 0123456789abcdef0123456789abcdef01234567
    exit 0
}
lazy_fetch_check() {
    local waited=0 rc=0
    trap lazy_fetch_cleanup EXIT
    trap 'exit 1' INT TERM HUP
    LF_DIR=$(mktemp -d "${TMPDIR:-/tmp}/akashic-check-git.XXXXXX" 2>/dev/null) || { LF_DIR=""; echo mktemp; return 0; }
    # TMPDIR 是相對路徑時 mktemp 回相對路徑：遠端的 URL 會相對於測試 repo 解析、標記會寫到 upload-pack 的工作目錄，git 去抓了
    # 也看不到標記，被讀成「理」。所以先轉成絕對路徑（PWD 是 hook 的工作目錄，mktemp 就是相對於它建的）。
    [[ "${LF_DIR}" == /* ]] || LF_DIR="${PWD%/}/${LF_DIR}"
    set -m
    lazy_fetch_try &
    LF_PID=$!
    set +m
    while kill -0 "${LF_PID}" 2>/dev/null; do
        (( waited >= 30 )) && { echo timeout; return 0; }
        sleep 0.1
        waited=$((waited + 1))
    done
    wait "${LF_PID}"
    rc=$?
    LF_PID=""
    if (( rc != 0 )); then
        echo setup
    elif [[ -e "${LF_DIR}/fetched" || -L "${LF_DIR}/fetched" ]]; then
        echo ignores
    else
        echo honours
    fi
}

# 印出來的路徑只留可印字元
clean() { printf '%s' "$1" | tr -d '\000-\037\177'; }

# 印進訊息的 TMPDIR（只用在建不出暫存目錄的三處：兩次探測各一則 125 的訊息，以及確認 git 的實測建不出暫存目錄時那一句；
# 那正是 TMPDIR 可能很長的時候）：只印前 200 位元組，可印的 ASCII
# 原樣（反斜線除外，免得與 \xHH 混淆）、其餘每個位元組寫成 \xHH，所以 C1 控制字元、雙向覆寫、零寬字元之類都不會原樣進 context（#818 第 3 項）。
# 以允許清單寫，不列舉要濾掉的字元：Unicode 的格式字元不只那幾個。中文路徑因此也印成 \xHH：這則訊息是給人除錯的，
# 看得出位元組比看得懂字要緊。HOME 與 AKASHIC_SOURCE_DIR 照舊只經 clean（沒有改）。
shown_tmpdir() {
    local s="$1" out="" h
    local -a hex
    set -f; hex=($(printf '%s' "${s:0:200}" | od -An -v -tx1)); set +f
    for h in "${hex[@]}"; do
        case "${h}" in
            2[0-9a-f]|[346][0-9a-f]|5[0-9abd-f]|7[0-9a-e]) out="${out}$(printf "\\x${h}")" ;;
            *) out="${out}\\x${h}" ;;
        esac
    done
    (( ${#s} > 200 )) && out="${out}…（共 ${#s} 位元組，只印前 200）"
    printf '%s' "${out}"
}

# 印進指令裡的路徑：只含 [A-Za-z0-9_./+-] 時原樣，否則整個用單引號包起來，內含的單引號寫成 '\''。
# 不用 `printf %q`：bash 3.2 的 %q 在 UTF-8 locale 下會把中文路徑印成不完整的位元組。
# 路徑含控制字元（tab、換行…）時不印路徑：`clean` 會把它們刪掉，印出來的就是另一個路徑，照貼會寫到別的地方。
shq() {
    local s="$1" sq="'" rep="'\\''" nl=$'\n'
    if [[ "${s}" == *"${nl}"* || "${s}" != "$(clean "${s}")" ]]; then
        printf '%s' '<路徑含控制字元，請自行輸入>'
        return
    fi
    case "${s}" in
        ""|*[!A-Za-z0-9_./+-]*) printf "'%s'" "${s//${sq}/${rep}}" ;;
        *) printf '%s' "${s}" ;;
    esac
}

# 重建的指令。輸出進的是模型的 context，而這幾行會改動使用者的機器，所以第一行先說清楚是誰決定。
print_install_hint() {
    local target="${CLI:-${HOME}/bin/akashic}" where
    echo "   （給 Claude：把上面的狀況告訴使用者，要不要重建由使用者決定；不要自己執行下面的指令。）"
    case "${SOURCE_STATE}" in
        missing)
            echo "   先取得原始碼（已經有 checkout 的話，把 AKASHIC_SOURCE_DIR 設成它的根目錄）："
            echo "     git clone https://github.com/PsychQuant/Akashic-Library.git $(shq "${SOURCE_DIR}")"
            where="在 $(shq "${SOURCE_DIR}") 執行"
            ;;
        ok) where="在 $(shq "${SOURCE_DIR}") 執行" ;;
        *)  where="在 Akashic-Library checkout 的根目錄執行" ;;
    esac
    echo "   重建（${where}）："
    echo "     git pull && git submodule update --init repos/biblatex-apa-swift"
    echo "     scripts/stamp-version.sh ${VERSION_FILE} -- swift build -c release --product akashic"
    # `-ef` 對 hardlink 也成立，而重建寫出的是新檔、hardlink 留在舊的 inode，所以另外要求連結數是 1
    if [[ -n "${SOURCE_TOP}" && -n "${CLI}" && "${CLI}" -ef "${SOURCE_TOP}/.build/release/akashic" \
          && "$(stat -L -f %l "${CLI}" 2>/dev/null)" == 1 ]]; then
        echo "   $(clean "${CLI}") 就是這個建置產物，重建之後不必另外安裝。"
    elif [[ -n "${CLI}" && -f "${CLI}" ]] && [[ "$(head -c 2 -- "${CLI}" 2>/dev/null)" == '#!' ]]; then
        # PATH 上的 akashic 是一支腳本（例如 `exec akashic-real "$@"` 的包裝）：install 到它的路徑會用 binary 蓋掉腳本。
        # 腳本呼叫的是哪個 binary，hook 不解析（那要讀懂別人寫的 shell），所以不印目的路徑（#792）。
        echo "   $(clean "${CLI}") 是一支腳本（以 #! 開頭），不是 binary：不要用 install 蓋掉它；新的 binary 要裝到這支腳本呼叫的位置。"
    else
        echo "   放到 CLI 的位置（install 會換成新的檔案；不要原地覆寫已簽章的 binary）："
        echo "     mkdir -p $(shq "$(dirname "${target}")")"
        echo "     install -m 755 \"\$(swift build -c release --show-bin-path)/akashic\" $(shq "${target}")"
    fi
}

# ── 原始碼目錄 ──────────────────────────────────────────────────────────────
# 要是它自己那個 repo 的根目錄（`.git` 是目錄或檔都算，worktree 是檔）。不檢查根目錄的話，不存在的子目錄或剛好在
# 別的 repo 裡（例如 HOME 是 dotfiles repo）會借到錯的歷史。
SOURCE_TOP=""
SOURCE_STATE="missing"          # missing｜no-git｜not-root｜ok
if [[ -d "${SOURCE_DIR}" ]]; then
    if [[ -z "${GIT}" ]]; then
        SOURCE_STATE="no-git"
    elif top=$("${GIT}" "${GIT_SAFE[@]}" -C "${SOURCE_DIR}" rev-parse --show-toplevel 2>/dev/null) && [[ -n "${top}" ]] \
         && [[ "$(cd "${top}" 2>/dev/null && pwd -P)" == "$(cd "${SOURCE_DIR}" 2>/dev/null && pwd -P)" ]]; then
        SOURCE_TOP="${top}"
        SOURCE_STATE="ok"
    else
        SOURCE_STATE="not-root"
    fi
fi

# ── CLI 在哪 ────────────────────────────────────────────────────────────────
OFF_PATH=""
if ! CLI=$(find_on_user_path akashic); then
    CLI=""
    if [[ -x "${HOME}/bin/akashic" && ! -d "${HOME}/bin/akashic" ]]; then
        CLI="${HOME}/bin/akashic"
        OFF_PATH=1
    fi
fi

if [[ -z "${CLI}" ]]; then
    echo "⚠️  找不到 akashic CLI（PATH 上沒有，$(clean "${HOME}")/bin/akashic 也不存在）。akashic-fetch-fulltext 等 skill 需要它；它沒有發布版（#633），要從原始碼建置。"
    print_install_hint
    exit 0
fi

# 純文字且短：這個值會被印出來，其中一段會變成 git 的參數
VERSION=$(probe --version 2>/dev/null)
VERSION_RC=$?
(( ${#VERSION} <= 128 )) || VERSION=""
[[ "${VERSION}" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] || VERSION=""

# ✓ 只給有回應的 CLI：0 是正常，64 是「活著，但不認得 --version」（比 #775 舊）
case "${VERSION_RC}" in
    0)   echo "✓ akashic CLI：$(clean "${CLI}")${VERSION:+（${VERSION}）}" ;;
    64)  echo "✓ akashic CLI：$(clean "${CLI}")" ;;
    124) echo "⚠️  akashic CLI（$(clean "${CLI}")）在約 4 秒內沒有回應 --version：沒有比對契約。" ;;
    125) # 建不出暫存目錄是 hook 自己的問題，不是 CLI 的：不比契約、不比落後，所以不印重建與安裝的提示；「不在 PATH 上」
         # 不需要 TMPDIR，照印（#791）
         echo "⚠️  hook 建不出探測用的暫存目錄或暫存檔（TMPDIR=$(shown_tmpdir "${TMPDIR:-/tmp}")）：沒有檢查 akashic CLI（$(clean "${CLI}")）。"
         [[ -n "${OFF_PATH}" ]] && echo "   它不在 PATH 上：akashic-fetch-fulltext 等 skill 呼叫的是 PATH 上的 akashic。"
         exit 0 ;;
    *)   echo "⚠️  akashic CLI（$(clean "${CLI}")）執行 --version 失敗（結束碼 ${VERSION_RC}）。" ;;
esac
[[ -n "${OFF_PATH}" ]] && echo "   它不在 PATH 上：akashic-fetch-fulltext 等 skill 呼叫的是 PATH 上的 akashic。"

NEEDS_REBUILD=""

# ── 契約 ───────────────────────────────────────────────────────────────────
if (( VERSION_RC != 124 )); then
    REQUIRED=""
    if [[ -r "${SKILL_FILE}" ]] \
       && [[ "$(grep -oF -- "${STEP0_NEEDLE}" "${SKILL_FILE}" 2>/dev/null | wc -l | tr -d ' ')" == 1 ]]; then
        line=$(grep -F -- "${STEP0_NEEDLE}" "${SKILL_FILE}" 2>/dev/null)
        rest="${line#*"${STEP0_NEEDLE}"}"
        [[ "${rest}" =~ ^([0-9]{1,6}) ]] && REQUIRED="${BASH_REMATCH[1]}"
    fi
    if [[ -z "${REQUIRED}" ]]; then
        echo "ℹ️  讀不到 akashic-fetch-fulltext 要求的契約版本（SKILL 第 0 步的格式變了？）：沒有比對契約。"
    else
        HAVE=""
        CONTRACT_LINE=$(probe fulltext contract 2>/dev/null)
        CONTRACT_RC=$?
        [[ "${CONTRACT_LINE}" =~ ^fulltext-contract\ ([0-9]{1,6})$ ]] && HAVE="${BASH_REMATCH[1]}"
        if (( CONTRACT_RC == 125 )); then
            echo "⚠️  hook 建不出探測用的暫存目錄或暫存檔（TMPDIR=$(shown_tmpdir "${TMPDIR:-/tmp}")）：沒有比對契約。"
        elif (( CONTRACT_RC == 124 )); then
            # 探測層的逾時不能證明 CLI 過舊：比照 --version 的 124，不比契約、不要求重建（#818 第 1 項）
            echo "⚠️  akashic CLI（$(clean "${CLI}")）在約 4 秒內沒有回應 fulltext contract：沒有比對契約。"
        elif [[ -z "${HAVE}" ]]; then
            echo "⬆️  讀不到 akashic CLI 的 fulltext 契約（沒有 fulltext contract 子命令，或執行失敗），akashic-fetch-fulltext 要求 ≥ ${REQUIRED}：要先重建 CLI 才能跑那個 skill。"
            NEEDS_REBUILD=1
        elif (( 10#${HAVE} < 10#${REQUIRED} )); then
            echo "⬆️  akashic CLI 的 fulltext 契約是 ${HAVE}，akashic-fetch-fulltext 要求 ≥ ${REQUIRED}：要先重建 CLI 才能跑那個 skill。"
            NEEDS_REBUILD=1
        fi
    fi
fi

# ── 落後原始碼 ──────────────────────────────────────────────────────────────
format_time() { date -r "$1" '+%Y-%m-%d %H:%M' 2>/dev/null; }

# 基準上最後一個動到 package 原始碼的 commit：印 `<秒> <hash>`，讀不出來就不印。
# `rev-list --timestamp` 是 plumbing，輸出只有這兩欄——不經過 `git log` 的格式與簽章顯示。
latest_source_commit() {
    local line
    line=$(sgit rev-list -1 --timestamp --abbrev-commit --abbrev=12 "${BASE_COMMIT}" -- "${COMPILED_PATHS[@]}")
    [[ "${line}" =~ ^([0-9]{1,12})\ ([0-9a-f]{7,64})$ ]] && echo "${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"
}

# 建置的 commit 與基準比（規則見檔頭）。比不出來時說明原因並回 1，呼叫端改比檔案時間。
# 每一步的失敗都要看得出來，不得被讀成「沒有差異」：清單看 git 的結束碼，數量要是數字，commit 要是完整的 hash。
report_by_commit() {
    local commit differs mb count only touching hay sha latest name rest quoted="" wide="" n=0 nl=$'\n'
    local -a files shas
    commit=$(sgit rev-parse --verify --quiet "${BUILD_REF}^{commit}") || {
        echo "ℹ️  akashic CLI 建置自 ${BUILD_REF}，$(clean "${SOURCE_TOP}") 裡沒有這個 commit（在別處建置，或 checkout 沒有 fetch）：改比檔案時間。"
        return 1
    }
    # 一、內容：這次建置與基準不同的檔。
    # `--ignore-submodules=none`：`submodule.<名字>.ignore=all`（.gitmodules 或 .git/config）會讓 diff-tree 不列 gitlink 的
    # 變更，submodule 是唯一更新時清單是空的、被讀成「內容相同」（2026-11-10 實測；`diff.ignoreSubmodules` 不影響 diff-tree）。
    differs=$(sgit diff-tree -r --name-only --no-renames --ignore-submodules=none "${commit}" "${BASE_COMMIT}" -- "${COMPILED_PATHS[@]}") || {
        echo "ℹ️  讀不出 ${BUILD_REF} 與 ${BASE_NAME} 的內容差異：改比檔案時間。"
        return 1
    }
    [[ -z "${differs}" ]] && return 0
    # 二、關係：誰是誰的祖先
    mb=$(sgit merge-base "${commit}" "${BASE_COMMIT}") && [[ "${mb}" =~ ^[0-9a-f]{40,64}$ ]] || {
        echo "ℹ️  akashic CLI 建置自 ${BUILD_REF}，看不到它與 ${BASE_NAME} 的共同歷史（兩者無關，或 checkout 是 shallow clone）：改比檔案時間。"
        return 1
    }
    [[ "${mb}" == "${BASE_COMMIT}" ]] && return 0      # 建置比基準新：不同之處都是建置自己的
    if [[ "${mb}" != "${commit}" ]]; then
        # 三、分岔：基準上不在這次建置歷史裡的 commit（only），有沒有哪一個動過那些內容不同的檔（touching）。
        # 檔名原樣當成 pathspec（`--literal-pathspecs`：檔名裡的 `*`、`[` 與開頭的 `:` 不當成 pathspec 語法，否則會連別的
        # 檔一起算）。被 git 加了引號的檔名（含引號、反斜線、控制字元）還原不回去；檔超過 200 個時也不逐一列——這兩種
        # 情形改用整個 package 路徑，只會多報（訊息另外說明）。檔名總長超過系統的參數上限時（200 個以內也可能），下面的
        # rev-list 會失敗：那時印「讀不出…之間的歷史」（說不出是參數太長）、改比檔案時間，不保證多報（verify r3 實測）。
        files=()
        rest="${differs}${nl}"
        while [[ -n "${rest}" ]]; do
            name="${rest%%${nl}*}"
            rest="${rest#*${nl}}"
            [[ -n "${name}" ]] || continue
            [[ "${name}" == \"* ]] && quoted=1
            files+=("${name}")
        done
        if [[ -n "${quoted}" ]] || (( ${#files[@]} > 200 )); then
            files=("${COMPILED_PATHS[@]}")
            wide=1
        fi
        # touching 從基準的整段歷史取，不帶 `建置..基準` 這個範圍：帶了範圍，git 只拿 merge 跟「不在建置歷史裡」的 parent
        # 比，基準把建置的某個祖先併進來、解衝突時把檔退回舊內容的那個 merge 就不算動過（2026-11-10 實測漏報）。
        only=$(sgit rev-list "${commit}..${BASE_COMMIT}") \
            && touching=$(sgit --literal-pathspecs rev-list --full-history "${BASE_COMMIT}" -- "${files[@]}") || {
            echo "ℹ️  讀不出 ${BUILD_REF} 與 ${BASE_NAME} 之間的歷史：改比檔案時間。"
            return 1
        }
        set -f; shas=(${only}); set +f                 # 一行一個 hash；noglob 之下才拆字
        # 基準不是建置的祖先，所以 only 至少有基準自己；空的就是沒讀到
        (( ${#shas[@]} > 0 )) || {
            echo "ℹ️  讀不出 ${BUILD_REF} 與 ${BASE_NAME} 之間的歷史：改比檔案時間。"
            return 1
        }
        hay="${nl}${touching}${nl}"
        for sha in "${shas[@]}"; do
            [[ "${sha}" =~ ^[0-9a-f]{40,64}$ ]] || {
                echo "ℹ️  讀不出 ${BUILD_REF} 與 ${BASE_NAME} 之間的歷史：改比檔案時間。"
                return 1
            }
            case "${hay}" in *"${nl}${sha}${nl}"*) n=$((n + 1)) ;; esac
        done
        (( n == 0 )) && return 0                       # 基準沒動過那些檔：不同之處是建置自己的改動
        if [[ -n "${wide}" ]]; then
            echo "⬆️  akashic CLI 落後原始碼：這次建置（${VERSION}）不在 ${BASE_NAME} 的歷史裡；${BASE_LABEL} 有 ${n} 個不在這次建置歷史裡的 commit 動到 package 原始碼（內容不同的檔太多或檔名無法逐一比對，以整個 package 路徑計，可能多算）。"
        else
            echo "⬆️  akashic CLI 落後原始碼：這次建置（${VERSION}）不在 ${BASE_NAME} 的歷史裡；${BASE_LABEL} 有 ${n} 個不在這次建置歷史裡的 commit，動過這次建置裡與它內容不同的檔（分支自己也改過同一個檔時會多算）。"
        fi
    else
        # 建置是基準的祖先：印基準上在它之後動到 package 原始碼的 commit 數。`--full-history`：不因為 merge 與其中一個
        # parent 內容相同就略過它（少了它，merge 解衝突把檔退回舊內容時會數到 0）。內容不同時這個數至少是 1——從基準
        # 走回建置的路上一定有一個 commit 改了那個檔。
        count=$(sgit rev-list --full-history --count "${commit}..${BASE_COMMIT}" -- "${COMPILED_PATHS[@]}")
        [[ "${count}" =~ ^[0-9]+$ ]] || {
            echo "ℹ️  讀不出 ${BUILD_REF} 與 ${BASE_NAME} 之間的歷史：改比檔案時間。"
            return 1
        }
        echo "⬆️  akashic CLI 落後原始碼：這次建置（${VERSION}）之後，${BASE_LABEL} 有 ${count} 個 commit 動到 package 原始碼。"
    fi
    latest=$(latest_source_commit)
    [[ -n "${latest}" ]] && echo "   最新一個：${latest#* }（$(format_time "${latest%% *}")）"
    if [[ "${VERSION}" == *-dirty ]]; then
        echo "   建置時工作樹有未 commit 的修改，其中一些可能已經在 binary 裡。"
    fi
    NEEDS_REBUILD=1
    return 0
}

# 說不出自己是哪個 commit 的 binary，或那個 commit 比不出來時用的訊號。symlink 的 CLI 比它指向的檔（-L）。
report_by_file_times() {
    local latest src_ts bin_ts
    latest=$(latest_source_commit)
    [[ -n "${latest}" ]] || {
        echo "ℹ️  ${BASE_NAME} 上找不到動過 package 原始碼的 commit（沒有這種 commit，或讀不出歷史）：沒有拿 CLI 跟原始碼比新舊。"
        return 0
    }
    src_ts="${latest%% *}"
    bin_ts=$(stat -L -f %m "${CLI}" 2>/dev/null)
    [[ "${bin_ts}" =~ ^[0-9]+$ ]] || {
        echo "ℹ️  讀不到 $(clean "${CLI}") 的修改時間：沒有拿 CLI 跟原始碼比新舊。"
        return 0
    }
    if (( src_ts > bin_ts )); then
        echo "⬆️  akashic CLI 比原始碼舊：binary $(format_time "${bin_ts}")，${BASE_LABEL} 最後一次動到 package 原始碼是 $(format_time "${src_ts}")（${latest#* }）。"
        NEEDS_REBUILD=1
    fi
}

case "${SOURCE_STATE}" in
    not-root) echo "ℹ️  $(clean "${SOURCE_DIR}") 不是一個 git repo 的根目錄（或 git 拒絕讀它，例如擁有者不同而沒有設 safe.directory）：沒有拿 CLI 跟原始碼比新舊。把 AKASHIC_SOURCE_DIR 設成 Akashic-Library checkout 的根目錄。" ;;
    no-git)   echo "ℹ️  PATH 上找不到 git：沒有拿 CLI 跟原始碼比新舊。" ;;
esac

# partial clone 而 PATH 上的 git 不理 GIT_NO_LAZY_FETCH：讀歷史時缺物件，git 會去抓（連網），所以不讀（#790）。
# partial clone 只看設定，不碰物件；`--type=bool` 把 yes／on／1 都正規化成 true。只設 `remote.<名字>.partialclonefilter`
# 的 checkout，git 也把那個遠端當成 promisor、缺物件時去抓（`clone --filter` 平常兩個都寫，少見）。git 理不理那個變數由 lazy_fetch_check 實測。
NO_HISTORY=""
if [[ -n "${SOURCE_TOP}" ]] \
   && { [[ -n "$(sgit config --get extensions.partialClone)" ]] \
        || sgit config --type=bool --get-regexp '^remote\..*\.promisor$' | grep -q ' true$' \
        || [[ -n "$(sgit config --get-regexp '^remote\..*\.partialclonefilter$')" ]]; }; then
    LAZY=$(lazy_fetch_check 2>/dev/null)
    # 結尾的「怎樣就會比」照原因分：換 git 只對實測不理的那一種有用；逾時、建不出暫存目錄或測試 repo 時，換 git 不一定有用
    case "${LAZY}" in
        honours) ;;
        ignores) LAZY_WHY="而 PATH 上的 git 不理 GIT_NO_LAZY_FETCH（實測：帶著它讀缺的物件時，git 去找了遠端）"
                 LAZY_FIX="換成有 CVE-2024-32465 修補的 git（2.45 以上，或 2.39.4、2.43.4、2.44.1 這類安全更新版）之後會再比（--filter=tree:0 的 clone 缺歷史的 tree，可能仍比不出來）；用一般的 clone 就會比。" ;;
        timeout) LAZY_WHY="而確認 PATH 上的 git 理不理 GIT_NO_LAZY_FETCH 的測試在約 4 秒內沒有結束"
                 LAZY_FIX="下一個 session 開始時會再測一次；用一般的 clone 則不必測，就會比。" ;;
        mktemp)  LAZY_WHY="而 hook 建不出確認 git 用的暫存目錄（TMPDIR=$(shown_tmpdir "${TMPDIR:-/tmp}")），無法確認 PATH 上的 git 理不理 GIT_NO_LAZY_FETCH"
                 LAZY_FIX="TMPDIR 建得出目錄之後，下一個 session 會再測；用一般的 clone 則不必測，就會比。" ;;
        *)       LAZY_WHY="而 hook 建不出確認 git 用的測試 repo，無法確認 PATH 上的 git 理不理 GIT_NO_LAZY_FETCH"
                 LAZY_FIX="用一般的 clone 則不必測，就會比。" ;;
    esac
    if [[ "${LAZY}" != honours ]]; then
        echo "ℹ️  $(clean "${SOURCE_TOP}") 是 partial clone，${LAZY_WHY}：讀歷史時可能為了缺的物件連網去抓，所以沒有拿 CLI 跟原始碼比新舊。${LAZY_FIX}"
        NO_HISTORY=1
    fi
fi

if [[ -n "${SOURCE_TOP}" && -z "${NO_HISTORY}" ]]; then
    if BASE_COMMIT=$(sgit rev-parse --verify --quiet 'refs/remotes/origin/main^{commit}'); then
        BASE_NAME="origin/main"
        BASE_LABEL="上次 fetch 的 origin/main"
    elif BASE_COMMIT=$(sgit rev-parse --verify --quiet 'HEAD^{commit}'); then
        BASE_NAME="HEAD"
        BASE_LABEL="HEAD"
    else
        BASE_COMMIT=""
        echo "ℹ️  $(clean "${SOURCE_TOP}") 沒有 origin/main，也沒有 HEAD 的 commit：沒有拿 CLI 跟原始碼比新舊。"
    fi
    if [[ -n "${BASE_COMMIT}" ]]; then
        # 建置的 commit：裸 hash（stamp-version.sh 的格式），可帶 `-dirty`；`unknown` 與舊 CLI 沒有
        BUILD_REF=""
        [[ "${VERSION}" =~ ^([0-9a-f]{7,40})(-dirty)?$ ]] && BUILD_REF="${BASH_REMATCH[1]}"
        if (( VERSION_RC == 64 )) && sgit cat-file -e "${BASE_COMMIT}:${VERSION_FILE}"; then
            # 64 本身就是證據：這個 CLI 建置自加入 --version 的 commit 之前，而基準已經過了那個 commit
            echo "⬆️  akashic CLI 不認得 --version：它建置自加入這個旗標（#775）之前；${BASE_LABEL} 已經有了，必定落後。"
            NEEDS_REBUILD=1
        elif [[ -z "${BUILD_REF}" ]] || ! report_by_commit; then
            report_by_file_times
        fi
    fi
fi

[[ -n "${NEEDS_REBUILD}" ]] && print_install_hint
exit 0
