# HL4W NixOS Configuration Changelog

所有重要的项目变更都将记录在此文件中。

格式基于 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.0.0/)。

> 约定：版本号前两段跟随所锁定的 NixOS 发布代，末两位是项目在该代内的发布序号（`v26.05.NN`，规则见[术语表](glossary_cn.md)），每打一个 tag 序号加一、切代时从 `01` 重新开始；每个版本节点列一个 `## [版本] - 日期` 标题，节点内每次提交均以**当日日期**开一个新的小节，当日所有改动聚合在该节下，便于按日期追踪该代内的变更。

## [v26.05.05] - 2026-12-28
> 版本号规则改写后的首个版本节点：前两段是 NixOS 发布代、末两位是代内发布序号（规则见[术语表](glossary_cn.md)）。`v26.05.05` 仍锁定 `nixos-26.05`，序号 `05` 承接旧规则时代的 `v0.1.5`，下一个版本是 `v26.05.06`。

### 2027-01-01

#### 变更
- **server 主机不再播种壁纸、不再装 pywal 与壁纸监听器**（`home/common/shell.nix`、`home/common/pywal.nix`、`home/common/wallpaper-watcher.nix`）：① `shell.nix` 里播种 `~/Pictures/Wallpapers` 的那条 `home.file` 改为包在 `lib.mkIf hasDesktop` 内，判据直接复用 `home/common/foot.nix` 已有的 `osConfig ? desktop`，没有新造判断 —— server 主机不 import `modules/desktops/desktop.nix`，`osConfig` 里没有 `desktop` 子树，而这台机器上 SDDM / niri / Noctalia / foot 一个消费该目录的地方都没有（此前是播种之后无人读取）。② `pywal.nix` 与 `wallpaper-watcher.nix` 改为按 `lib.attrByPath [ "desktop" "wallpaperColor" "enable" ] false osConfig` 守卫（与 `shell.nix` 的 `wpEnabled`、`cli.nix` 的取色档同一个表达式）：server 上子树缺失即取 `false`，整块不生效，于是 `pywal` + `imagemagick` + `python3` 与两个 user unit（它们带着 `WantedBy=graphical-session.target`，而这台机器永远进不了该 target）一并从闭包里消失。监听器的脚本落盘与它的 unit 留在**同一个** `mkIf` 里，`Requires=pywal.service` 因此不会指向一个被 gate 掉的 unit。③ 桌面与笔记本主机仍取选项默认值 `true`，求值结果不变；唯一可见的差别是 `desktop.wallpaperColor.enable = false` 现在真的整条链路一起关 —— 以前只去掉包、`wp-*` 别名与 starship 配色，两个 unit 仍留着。④ **有意不处理的边界**：本次去掉的是播种与空转服务，不是壁纸字节 —— flake 里的路径字面量保留 `<hash>-source` 前缀，任何一处仓库文件引用都早已把整棵源树（含 `wallpapers/`）带进闭包，要连图片本身一起排除得把它移出 flake 源。⑤ 未动的部分：`desktop.wallpaperPath`、`sddm.nix` 的背景 / `rotateBackground`、`unified-theme.nix` 的 `/etc/skel` 副本、`foot.nix` 首登的 `wal -i` 兜底 —— 它们都在 `desktop.nix` 之后，server 上本来就求值不到

### 2026-12-29

#### 移除
- **移除 `qutebrowser`**（`home/common/apps.nix`）: 从 `home.packages` 删掉，并连带删掉整个 `nixpkgs.config.permittedInsecurePackages` 块 —— `"qutebrowser-3.7.0"` 是它唯一的条目（上游以 *Still accepts eMudhra TLS certs* 标记为 insecure），留着只会变成空声明。全仓库搜索确认没有其它接线：没有 `xdg.mimeApps` / `defaultApplications` 条目、没有 autostart 或 anyrun 的 `.desktop` 项、没有主机级开关，也不存在需要改指的默认浏览器 —— `niri.apps.browser` / `hyprland.apps.browser` 默认就是 `firefox`，`apps.nix` 只是把包装上而已。`scripts/check-combos.sh` 从「已知取舍」列表里删掉「`nix flake update` 后需同步放行版本号」这一条，失败提示中关于包属性漂移的例子只保留 dms-shell → dux-shell 更名
- **清理删除后留下的悬空引用**（`docs/customize{,_cn}.md`）: `home.packages` 的行号引用由 `12-23` 重定位为 `4-14`；`permittedInsecurePackages` 那段不再指向 `home/common/apps.nix:4-10`（该块已不存在）。结论本身（「必须在 HM 模块里声明，写在系统层不生效」）保留，只去掉已空的范例指针。描述旧版 insecure 放行的历史 CHANGELOG 条目按惯例不回改

#### 文档
- **安装介质镜像由中科大改为清华**（`docs/getting-started{,_cn}.md`）：「安装介质」一行原本指向中科大的 `nixos-releases` 页面下载国内 ISO，但该路径实测 404，且中科大只镜像 `nix-channels`（频道 tarball 与 `store` 二进制缓存，完全没有 ISO）。链接改为清华 TUNA 的 `nixos-images/nixos-26.05/` 目录，其中列有并可下载 `x86_64` ISO。只改了这一格里的下载链接；`lib/cache.nix` 里的 `nix-channels/store` substituter 未动 —— `nixos-26.05` 是频道路径，没有 `nix-cache-info`，不能当二进制缓存用

#### 变更
- **装机体检收窄到目标主机、失败不再阻断安装**（`scripts/install{,_cn}.sh`）：原先的可选步骤跑的是全量 `nix flake check --no-build` —— 它既会对所有 `nixosConfigurations` 求值，又会把每台主机的 `checks.<system>.*` 全部走一遍，新建一台主机却要为别人的主机付求值成本，且任一台报错就整条命令非零退出、后续 check 不再执行。现在改为：① 先用纯求值的 `nix eval --json .#checks.x86_64-linux --apply builtins.attrNames` 列出 check 名（不构建任何东西），按 `<主机名>-` 前缀过滤出本机的那些，再对命中的 check 逐个 `nix build --no-link`。其余主机就只在「列名」这一步参与求值 —— `lib/checks/default.nix` 的 `foldl'` 决定属性集必须先求出每台主机的 `checksForHost`，这一层绕不开；但不再构建别人的 check，也不再触发 `nix flake check` 对 `nixosConfigurations` 的那层求值校验。② check 名不硬编码成 `<host>-niri-config`：名称由 `lib/checks` 按 `desktop.windowManager` 分派，server 类主机一个都不产出，所以先列名再过滤；一台都没命中时明确告警「这既不是通过也不是失败」，而不是静默当成通过。③ 语义仍是**辅助闸门**：列名失败与 check 失败都只 `warn`，调用点保持 `validate_host_checks || true`，`set -e` 下不会让 `nixos-install` 停下。④ 收尾速查表里的 `nix flake check` 补上 `--no-build`（不带它会把 niri / Hyprland 闭包拉进 Live ISO），并新增提示：改过共享模块（`hosts/common/`、`modules/`）或发版前手动跑一次全量检查；同时给出「先列名、再 build 单项」的本机 checks 示例命令。代价是构建本机 check 会把该主机的 niri / Hyprland 闭包拉进 Live ISO，所以这一步仍放在可选确认分支里
- **重跑安装脚本时语言与时区沿用主机配置里的现值，不再回落默认值**（`scripts/lib/host-config{,_cn}.sh`、`scripts/install{,_cn}.sh`、`scripts/setup-disk{,_cn}.sh`、`templates/host-template/configuration.nix`）：① 此前 `-L`/`-Z` 未显式给出时，`install.sh` 的兜底值直接是 `en_US` 与当前环境时区（Live ISO 上为 `UTC`），而 `-f/--force`（或交互时选择重写）会整份重写 `hosts/<host>/configuration.nix` —— 于是一台原本 `zh_CN` + `Asia/Shanghai` 的机器，只要重跑时忘了带 `-L`/`-Z`，`nixos-rebuild switch` 后就会变成英文 + UTC。现在两个值的来源统一为「显式参数 > 配置现值 > 环境探测（仅时区）> 内置默认」：新增 `host_config_detect_locale` 与 `host_config_detect_timezone` 从既有 `configuration.nix` 读出 `nixfiles.locale` / `time.timeZone`（后者用既有的 `host_config_valid_timezone` 校验；文件不存在 / 无该行 / 值非法都静默返回失败，因此新建主机的行为与以前完全一致），`-y` 打印「沿用配置里已有的值」，交互提示把现值标为默认项并写明回车即沿用。语言没有"环境探测"这一层（脚本自身的 `LANG` 与目标系统语言无关），时区保留该层。② 环境时区探测器由 `host_config_detect_timezone` 改名为 `host_config_detect_env_timezone`，与"读配置"的新函数区分开；`setup-disk{,_cn}.sh` 的兜底定义与三处调用同步改名，行为不变。③ `templates/host-template/configuration.nix` 里硬编码的 `nixfiles.locale = "zh_CN";` 改为注释示例 —— 照抄模板手写主机的人不再被强制成中文界面 + 中文字体 + 输入法。④ 未改的部分：显式 `-L`/`-Z` 仍最高优先；`SKIP_CONFIG_GEN`（配置已存在且未加 `-f`）分支依旧不写文件，只在显式传参与文件缺该行同时成立时打 warn；生成的配置仍无条件写入这两行
- **重跑安装脚本不再改写预置主机的桌面选项，中断过的运行也不再被当成已装好**（`scripts/install{,_cn}.sh`、`scripts/setup-disk{,_cn}.sh`、`flake.nix`、`docs/architecture{,_cn}.md`）：① **修掉「只要进了预置分支就必然 patch」的 bug**：`PREBUILT_HOST` 在 `hosts/<host>/configuration.nix` 存在且未加 `-f` 时即成立，而该分支会把 `WINDOW_MANAGER` / `DESKTOP_SHELL` / `POLKIT_AGENT` 填成 `niri` / `noctalia` / `kde`；`NEED_PATCH` 判的是这几个普通变量，于是它们恒非空，`patch_desktop_options` 在每次重跑时都用 sed 改写已存在的文件 —— 一台原本 `hyprland` + `dms` 的主机，重跑后不问一句就变回 `niri` + `noctalia`，也与脚本自己「绝不修改已跟踪文件」的契约相矛盾。现在在填默认值之前先把显式传参快照成 `WINDOW_MANAGER_REQUESTED` / `DESKTOP_SHELL_REQUESTED` / `POLKIT_AGENT_REQUESTED`，`NEED_PATCH` 与 sed 替换值只读这三个：不传参就不 patch，只传 `-W` 也不会连带改写 `-S` / `-P` 字段。② **新增 `--reconfigure`**：无视已存在的 `hosts/<host>/`，重新逐项询问（主机类型 / 窗口管理器 / 桌面 Shell / polkit / 目标语言 / 时区）并重新生成；旧目录与 `-f` 一样移到 `hosts/<host>_backup_<时间戳>`，不会直接覆盖丢数据，`usage()` 与配置摘要里都能看出本次是 reconfigure。③ **新增 `hosts/<host>/.install-incomplete` 标记**：在 `mkdir -p hosts/<host>` 之后、写任何模板之前创建，脚本收尾时删除（`setup-disk{,_cn}.sh` 在 `install.sh` 返回后再删一次兜底）；预置判定改为「配置文件存在**且**没有该标记」，于是生成中途被打断的运行会在下次重跑时重新询问并重新生成（先备份半成品目录 —— 缺 password 行 / 缺 desktop 块 / 缺结尾大括号的配置不能被「保留」），而已装好的主机没有标记、行为完全不变。`git_track` 在 `git add hosts/<host>` 之后立即把标记从索引里取消，点文件不会进提交；`-f` / `--reconfigure` 备份目录时标记随其余旧文件一起进备份目录。④ **`flake.nix` 的主机枚举排除名字含 `_backup_` 的目录**：`hostDirs` 在原有 `common` 排除之外加 `!(lib.hasInfix "_backup_" _)`，`-f` / `--reconfigure` 留下的 `<host>_backup_<时间戳>` 不再被当成主机参与求值 —— 它们没有 `home/hosts/<name>.nix`，仅因重装过一次就会让 `nix flake check` 失败；两份 architecture 文档同步了这段代码
- **更新模式重跑时六项配置逐项询问、只写回改动项**（`scripts/install{,_cn}.sh`、`scripts/lib/host-config{,_cn}.sh`、`docs/demo{,_cn}.md`、`docs/faq{,_cn}.md`）：① 此前进入更新模式（`hosts/<host>/configuration.nix` 已存在且未加 `-f`）后，`PREBUILT_HOST` 分支直接跳过主机类型 / 窗口管理器 / Shell / polkit 与目标语言 / 时区，只打印「沿用仓库配置」——用户既看不到现值，也无法在不整份重写的前提下改一项。② 现在**五项始终询问**（窗口管理器 / 桌面 Shell / polkit / 目标语言 / 时区），默认值由新增的 `host_config_detect_desktop_option`（同时认 `desktop.x = "..."` 与 `desktop = { x = "..."; }` 两种写法；锚定行首，因此不会把 `users.users.<u>.shell = pkgs.zsh;` 读成桌面 shell，也不会命中注释里的示例行）与既有的 `host_config_detect_locale` / `host_config_detect_timezone` 从配置文件读出，直接回车即保留。③ **主机类型只展示不修改**：它没有对应 option（生成期概念），新增 `host_config_detect_host_type` 从 imports 推导（无桌面配置 → server；有 `bluetooth.nix` import 或 `powerManagement` 块 → laptop；其余 → desktop），要改类型走 `--reconfigure` 或 `-T`；同时它**不再作为桌面三项提问的门控**，门控改为文件事实 `host_config_has_desktop_options`（server 没有这些 option，写进去会让 eval 报 does not exist）。④ **落盘只针对改动项**：`patch_desktop_options` 改名为 `patch_host_options` 并加固 —— 读写共用一套锚定正则（原实现是无锚定 `s///`，会改写注释里的示例行，出现「日志说改好了、文件语义没变」）、多个 `-e` 合并成一次 `sed -i`（替换一次、插入一次，避免中断留下半 patch 文件）、行不存在时以 dot 形态插到结尾 `}` 之前再读回校验、时区必须用 `|` 分隔符（值含 `/`，沿用 `s/` 会直接报 unknown option）、patch 后跑 `nix-instantiate --parse` 做纯语法校验（失败即 error，不静默放过）。⑤ `-y` 与 `[ ! -t 0 ]` 在更新模式下沿用现值、不 patch，并打印一行说明；显式传 `-W/-S/-P/-L/-Z` 时仍会 patch。⑥ 探测在目录被备份 `mv` 之前完成；`--reconfigure` 与 `.install-incomplete` 不采用探测值（半成品文件可能缺行 / 截断），改用静态默认。⑦ 契约注释由「绝不修改已跟踪文件」改为「不重写整份文件、只 patch 用户显式改动的单行 option」，并注明 patch 后该文件会被 `git_track` 带进暂存区。⑧ 删除 `SKIP_CONFIG_GEN` 分支里「`--locale` / `--timezone` 未写入，请手加一行」的两段 warn —— 这两项现在有 patch 路径。两份 demo / faq 文档与行为矩阵同步
- **交互模式重新能正确判定已存在的主机，两个安装脚本的结构也对齐了**（`scripts/install{,_cn}.sh`）：① **修掉交互模式下的主机判定顺序问题**：`install.sh` 把 `Username:` / `Hostname:` 提问放在 `hosts/$HOSTNAME/configuration.nix` 探测**之后**，于是不带 `-H` 的交互运行探测的是 `hosts//configuration.nix`，永远不命中 —— `HOST_EXISTS` 恒为 `0`、`.install-incomplete` 标记不被识别、`PREBUILT_HOST` 不成立、预置密码不被沿用且密码转为必填，随后又撞上 `SKIP_CONFIG_GEN` 的密码落地检查，因为「配置已存在且不重写」而直接中止。现在提问（连同用户名 / 主机名的正则校验）紧跟非交互必填校验之后、`HOST_EXISTS` 之前，更新模式、`--reconfigure`、中断标记与预置密码因此都读到真实主机名；`-y` 不受影响（缺 `-U` / `-H` 会更早报错）。② **桌面选项合法性校验对所有主机生效**：`HOST_TYPE_NAME` / `WINDOW_MANAGER` / `DESKTOP_SHELL` / `POLKIT_AGENT` 的校验原本嵌在 `PREBUILT_HOST` 判定的 `else` 分支里，预置主机会整段跳过，于是 `patch_desktop_options` 能把非法的 `-W` / `-S` / `-P` 值直接 sed 进已跟踪文件；现在 `else` 在校验之前收口，与上方注释声明的「无论交互输入还是命令行参数都需校验」一致。③ **`patch_desktop_options` 下移到各项校验之后**：它原本跑在密码 / cache-region / locale 三项「未写入」检查之前，于是一次注定要 abort 的运行已经先把 `hosts/<host>/configuration.nix` 改写了；现在放到最后、紧邻配置生成之前。④ **`install_cn.sh` 以修好的 `install.sh` 为基准重新对齐**：前三项它本来就是正确顺序，因此只把 GPU 检测段移到 `patch_desktop_options` 之后（与英文版一致）、并把三处合并成一行的提示拆成与英文版相同的行数；现在两版除译文外完全平行 —— 函数清单与顺序（12 个辅助函数）、条件嵌套、段落顺序一致 —— 用「剥离字符串字面量、忽略缩进」的骨架对比验证（两侧各 859 条结构行，仅剩 1 个 hunk：配置摘要的标签），两侧 `bash -n` 均通过
- **主机配置备份只保留最新一份**（`scripts/install{,_cn}.sh`、`scripts/lib/host-config{,_cn}.sh`）：① `-f` / `--reconfigure` / 中断标记残留 / 交互时选择覆盖这四条路径都会把 `hosts/<host>` 移进 `hosts/<host>_backup_<时间戳>`，此前每重装一次就多留一份。现在四处的 `mv` 统一走 `backup_host_dir()`，目标名已存在时追加 `_1` / `_2` 序号 —— 同一秒内二次触发原会 `mv` 进同名目录、形成 `hosts/x_backup_T/x` 的嵌套，既分不清哪份是哪份，也让清理漏删 —— 并把本次创建的路径记进 `NEW_BACKUP_PATH`，作为「保留哪一份」的凭据（不按时间戳排序去猜：同秒两份的时间戳完全相同，排序结果不确定）。② 新增 `host_config_prune_backups <host> <keep>`：遍历 `hosts/<host>_backup_*` 目录，保留 `keep`、其余整目录删除；`keep` 为空时一个都不删（没有凭据宁可留着）；未匹配到目录时不把字面量 glob 交给 `rm`（靠 `[ -d ]` 过滤，不依赖 `nullglob`）；再以 `case` 兜一层，确保别的主机的备份不被误删；删除失败只 `warn`，`set -e` 下不中断安装。③ 调用时机两处：生成分支在**密码硬校验通过之后**、`fi  # SKIP_CONFIG_GEN` 之前（即 `: > .install-incomplete` 之后、收尾删除 marker 之前 —— marker 之前的任何删除都可能抹掉唯一还能回滚的旧配置）；更新模式在 patch 分支结束之后（该路径通常没有新备份，`NEW_BACKUP_PATH` 为空即是空操作，属防御性兜底）。④ 用假目录实测：3 个 `<host>_backup_*` + 别的主机备份 + 同名形状的普通文件，剪枝后只剩传入的那份，其余干扰项全部保留；`keep` 为空与无匹配目录两种情况均不报错，两侧 `bash -n` 通过、骨架对比仍为 1 个 hunk
- **移除 rofi 模块与 Mod+P 电源菜单**（`home/common/rofi.nix`、`home/common/rofi/config.rasi`、`home/common/{default,lite}.nix`、`home/common/niri.nix`、`home/common/niri-config.nix`、`home/common/hyprland.nix`、`home/common/pywal.nix`、`scripts/wallpaper-color{,_cn}.sh`、`scripts/wallpaper-watcher{,_cn}.sh`、`modules/desktops/desktop.nix`、`hosts/demo/configuration.nix`、`home/hosts/demo.nix`、README 与 `docs/*`）：① `rofi.nix` 的三样产物 —— `config.rasi` 主题、`powermenu` 脚本、`~/.cache/current_wallpaper.rasi` 兜底 activation —— 在主题与按键都不再引用后失去唯一消费者，整模块与 `rofi/` 目录一并删除；`niri.apps.powerMenu` / `hyprland.apps.powerMenu` 选项和 `Mod+P` / `Super+P` 绑定随之移除，电源操作只留启动器里的 `power-*.desktop`（锁屏/注销/重启/关机，`xdg.dataFile` 写入 `~/.local/share/applications/`），其中锁屏项与 `Mod+Escape` 共用 `desktop.lockCommand`。② 只为 rofi 主题服务的取色残留同步清掉：`pywal.nix` 不再生成 `~/.cache/blurred_wallpaper.png`（75% + blur 50x30）与 `~/.cache/current_wallpaper.rasi`，`wallpaper-color{,_cn}.sh` / `wallpaper-watcher{,_cn}.sh` 里同样的模糊背景块删除；imagemagick 仍留在 `desktop.wallpaperColor` 档作为通用图像工具，但已无脚本依赖 `magick`。③ 回退后端 `launcherBackend = "rofi"` 保留（正式主机仍从 `apps.nix` 装 rofi 包），但仓库不再提供 rasi 主题与模糊背景，rofi 用上游默认主题；demo 的 `home.packages` 因此只剩 firefox + neovim。④ 文档与注释同步：收缩为「rofi powermenu 已移除」的表述（不写成迁移到 anyrun），涉及 README 启动器行与说明块、`docs/architecture{,_cn}.md` 的目录树/模块表/流程图/`lockCommand` 说明、`docs/shortcuts{,_cn}.md` 删除 `Mod+P` 行与「rofi（回退态）」细节小节、`docs/customize{,_cn}.md` 回退示例注释、`docs/faq_cn.md` 与 `docs/glossary{,_cn}.md` 的锁屏措辞
- **输入法收敛为单档，移除 `desktop.inputMethodEngine` 与 pinyin 最小档**（`modules/input-method/default.nix`、`scripts/check-combos.sh`、`hosts/demo/configuration.nix`、`home/common/lite.nix`、`modules/desktops/desktop.nix`、`README{,_cn}.md`、`docs/{faq,architecture}{,_cn}.md`）：① pinyin 档（只用 `fcitx5-chinese-addons`，不装 WowType addon / Catppuccin 主题 / WowType CLI，并把 `DefaultIM = "pinyin"` 写到系统级 `/etc/xdg/fcitx5/profile`）在真实主机上已无默认触发路径 —— demo 走 `en_US` 默认值、输入法整块被 `mkIf` 关掉，install.sh 生成的主机从不写这个选项，唯一使用点是 `check-combos.sh` 的合成主机。选项只剩一个可选值时不再保留单值 enum，`options.desktop.inputMethodEngine` 整个删除，模块只按 `enableInputMethod` 开 wowtype 全套（addons / 主题 / CLI / `pathsToLink` 不再包 `lib.optionals`）。② **代价**：`check-combos.sh` 原先靠 `inputMethodEngine = "pinyin"` 避免求值 `inputs.wowtype.packages.<system>.default`，删档后四个组合会共同 force WowType flake input —— 拉不到该 input、或它的包对着锁定的 nixpkgs 求值失败时，四个组合会一起失败且原因不在 WM / shell 接线上。脚本的「已知取舍」条目改写为陈述这一耦合，失败提示补上 wowtype 这一可能原因；没有引入 `--override-input wowtype` 之类的额外规避（那要求外部源码路径，脚本应保持零配置可跑）。③ 文档与注释同步（README、`docs/faq`、`docs/architecture` 及 `_cn`）：「两档 / wowtype 完整档 / pinyin 最小档」统一改为单档描述；`docs/architecture{,_cn}.md` 的 `desktop` 示例块删掉该选项那一行；`hosts/demo/configuration.nix` 里「想体验中文输入」由「加两行（含 pinyin 档）」改为只加 `nixfiles.locale = "zh_CN";`，并提示会连带构建 wowtype input（弱网可用 `WOWTYPE_SRC` 覆盖）。④ 外部若有人手写过 `desktop.inputMethodEngine`，升级后会报 `option does not exist`（仓库内各主机、模板与脚本均无此写法，已全库搜索确认）

### 2026-12-28

#### 文档
- **版本号规则改写为 `v26.05.NN` 形式**（`flake.nix` 头部注释、`docs/architecture{,_cn}.md`、`docs/shortcuts{,_cn}.md`、`docs/glossary{,_cn}.md`、`docs/CHANGELOG{,_cn}.md`）：原规则 `v0.1.NN ⇔ NixOS 26.NN` 把发布代放在第二段、末位没有代内序号，于是整代只能有一个版本号；新规则把发布代放到前两段、把代内发布序号放到末两位（补零两位），同一代内可连续发版。当前 `v26.05.05` 锁定 `nixos-26.05`，序号 `05` 承接原来的 `v0.1.5`（旧号末位就是这个序号），下一个版本是 `v26.05.06`；将来切到 `nixos-26.11` 时序号从 `v26.11.01` 重新开始。旧规则的空档说明按新规则重述：NixOS 只在 5 月 / 11 月发代，26.04 与 26.10 都不是发布代，因此第二段只会是 `26.05` / `26.11` 这类真实发布代，新规则下不会再出现指向空代的版本号（旧规则时代的 `v0.1.4` / `v0.1.10` 空缺是同一条理由）。`v0.1.1`–`v0.1.5` 的 tag 全部保留、不删除不移动，只作为旧规则时代的历史；历史 CHANGELOG 条目按惯例不回改

## [v0.1.5] - 2026-12-24
> 锁定 `nixos-26.05` 的版本节点：`v0.1.5` ⇔ NixOS 26.05（规则见[术语表](glossary_cn.md)）。该版本号在 26.05 代内冻结，以下日期小节按提交日期记录整代内的全部改动。

### 2026-12-28

#### 变更
- **新增 `nixfiles.locale` 系统语言开关，默认值由中文翻成英文**（`modules/system/default.nix`、`modules/system/fonts.nix`、`modules/desktops/desktop.nix`、`modules/desktops/sddm.nix`、`home/common/input-method.nix`、`hosts/demo/configuration.nix`）：① 新选项 `nixfiles.locale`（`enum [ "en_US" "zh_CN" ]`，**默认 `"en_US"`**），一个开关同时决定四件事——`i18n.defaultLocale`、字体是否装 CJK、`desktop.enableInputMethod` 的默认值、SDDM 登录页 locale 与日期格式。不用「分别给四个 option 赋值」是因为那能表达出「中文 locale + 没装 CJK 字体 = 候选窗全是方块」这类错配，单一开关让错配无法表达。② **默认值翻转的影响**：旧版把 `zh_CN.UTF-8` 写死在模块里，因此**不写这一行的老主机会变成英文界面 + 英文 SDDM 日期 + 英文桌面机默认关输入法**；补一行 `nixfiles.locale = "zh_CN";` 即可恢复中文。仓库自带的 `hosts/demo/configuration.nix` 也顺势改成不写这一项（并删掉原来的 `desktop.enableInputMethod = true` 与 `desktop.inputMethodEngine = "pinyin"`），demo 因此变成英文、不启用输入法、不装 CJK 字体——目的是把装机下载量压到最小；想在 demo 里体验中文输入，把那两行加回去即可。③ 删掉 `environment.variables` 的 `LANG` / `LC_ALL` / `LC_TIME` / `LC_MESSAGES`：`i18n` 模块本来就写 `/etc/locale.conf` + `environment.sessionVariables`，两处并存是两份事实来源，而 `LC_ALL` 会压倒一切 LC_* 分类（同块的 `LC_TIME`/`LC_MESSAGES` 实际从未生效，「英文界面 + 中文时间」这类错配正源于此）；要混排分类改用 `i18n.extraLocaleSettings`，用到的 locale 会被自动构建。④ 删掉 `i18n.extraLocales` 的两条硬编码：`en_US.UTF-8/UTF-8` 已在 `supportedLocales` 默认值里，`zh_CN` 由 `defaultLocale` / `extraLocaleSettings` 自动带入；保留它等于英文主机也白构建一份中文 locale。⑤ `desktop.enableInputMethod` 默认值改为 `config.nixfiles.locale == "zh_CN"`（英文桌面机不再白装 fcitx5 内核 + GTK/Qt IM 模块 + configtool，也不会被 niri/Hyprland 的 `spawn-at-startup` 拉起）；「英文界面 + 中文输入」显式写 `true` 即可，`fonts.nix` 的 `cjk` 派生量（`locale == zh_CN || attrByPath ["desktop" "enableInputMethod"] false config`）会自动补 CJK 字体，不会出现方块。用 `attrByPath` 而非 `config.desktop... or false`：server 主机整体没有 `desktop` 子树。⑥ `home/common/input-method.nix` 用 `lib.mkIf (attrByPath ["desktop" "enableInputMethod"] false osConfig)` 包住，系统层没启用时不写 `~/.config/fcitx5/profile`（旧版靠 demo 不 import 该文件规避，install.sh 生成的主机绕不过去）。⑦ `fonts.nix` 的 `minimalPackages` / `fullPackages` / `defaultFonts` / WPS 字体别名 `localConf` / `XDG_DATA_DIRS` / `WPS_FONT_ROOT` 全部按 `cjk` 分支：英文最小集补 `noto-fonts` 提供拉丁正文，英文完整集不再装 `noto-fonts-cjk-*` / 文泉驿 / 思源 / `ipaexfont`
- **时区不再写死 `Asia/Shanghai`，改为安装时按部署环境选择**（`modules/system/default.nix`、`scripts/install.sh`、`scripts/install_cn.sh`、`scripts/setup-disk.sh`、`scripts/setup-disk_cn.sh`、`scripts/lib/host-config{,_cn}.sh`）：模块里 `time.timeZone` 改为 `lib.mkDefault "UTC"`，主机配置里的普通定义直接生效（不需要 `mkForce`——本项在原模块里只有一条普通定义，没有 `nix.settings.substituters` 那种同优先级拼接问题）。**没有新增 `nixfiles.timeZone`**：`time.timeZone` 本身是一等 option（26.05 类型为 `nullOr (addCheck str nospace)`，上游默认 `null` = UTC + `timedatectl` 命令式），再包一层只会多出一个与上游同名概念的别名。装出来的机器时区由 `-Z/--timezone` 写入；默认值取**当前环境时区**（`$TZ` → `timedatectl show -p Timezone --value` → `UTC`，Live ISO 上通常是 `UTC`），不再假设部署者在国内。未写这一行的主机会回落到 UTC：仓库自带的 `hosts/demo/configuration.nix` 故意不写 `time.timeZone`，**demo 的时区因此是 UTC**
- **装机器可选中/英文目标系统：四套脚本新增 `-L/--locale`、`-Z/--timezone`**（`scripts/install{,_cn}.sh`、`scripts/setup-disk{,_cn}.sh`、`scripts/lib/host-config{,_cn}.sh`）：① 只影响**装出来的系统**，脚本自身提示语言不变（英文入口全英文、`_cn` 入口全中文），`--help` 与文档都写明这一点，避免有人以为选中文后提示会跟着变。② `install.sh` / `install_cn.sh`：解析并在生成主机配置时无条件写入 `nixfiles.locale` 与 `time.timeZone` 两行（**与 `--cache-region` 的「只写非默认值」不同**：`cn` 是仓库级网络档、有合理默认，而语言与时区是这台机器自己的事实，缺行时「这台机器为什么是英文」无从回答）；`desktop.enableInputMethod` 那一行由硬编码 `true` 改为按 `LOCALE` 求值。③ `setup-disk.sh` / `setup-disk_cn.sh`：克隆仓库后 `source` 对应语言的 `host-config*.sh` 复用同一个时区选择器（仓库版本过旧时退化为「直接输时区名」的简单提示，不在 `set -e` 下中断），交互问目标语言（`prompt_choice`）与时区（常用城市短表 + `timedatectl list-timezones` 关键字搜索，**不做 600 行分页**），再把结果透传成 `-L`/`-Z`；预置主机（配置已存在且未加 `-f`）跳过提问，由 `install.sh` 的 warn 打出该手加的行。④ `-y` 不新增必填项（默认 `en_US` + 环境时区），只在摘要里多打 `Target locale` / `Target timezone` 两行，便于 CI 日志追溯。⑤ 时区在生成配置前就用 `host_config_valid_timezone` 校验（优先用 tz 数据库，`timedatectl` 不可用时退化为 `Area/City` 形状校验），拼错的时区不会等到 `nixos-rebuild` 才以 `/etc/localtime` 指向不存在文件的形式暴露
- **修复英文链路 `--cache-region=global` 静默失效**（`scripts/lib/host-config.sh`）：`nixfiles.cache.region` 的注入此前只写在 `host-config_cn.sh`，英文版 `host-config.sh` 完全没有这段，`install.sh` 也只在「配置已存在、跳过生成」的分支里 warn，于是走英文入口的海外主机拿不到 global 档且毫无提示。现在两份库都有该注入（并互相注明必须同步），本次新增的 `nixfiles.locale` / `time.timeZone` 注入也一次写进两份，避免复制同一个缺陷
- **缓存源清单收敛到 `lib/cache.nix`、镜像砍到 3 个、补 `connect-timeout`**（新增 `lib/cache.nix`、新增 `scripts/lib/nix-cache.sh`，改 `flake.nix`、`modules/system/default.nix`、`scripts/setup-disk{,_en}.sh`）：① 清单此前有 4 份——`flake.nix` 的 `nixConfig.extra-substituters`、`flake.nix` outputs 的 let-block、`modules/system/default.nix` 的 fallback、`setup-disk{,_en}.sh` 的内联 heredoc，改一次要动四处。现在 Nix 侧只剩 `lib/cache.nix`（`nixConfig` 与 outputs 都 `import` 它，模块 fallback 也引用它）；shell 侧恢复 `scripts/lib/nix-cache.sh`，两个 setup-disk 脚本在 clone 仓库之后 `source` 并调用 `nix_cache_write_live_conf`，内联 heredoc 删除。那段逻辑原先必须在 clone **之前**执行才无法 source，现在改为 clone 之后写：副作用只有「Live ISO 恰好没带 git」这条兜底路径上的 `nix-env -iA nixos.git` 会走 ISO 默认源装一个包，可接受。② 去掉北外（`mirrors.bfsu.edu.cn`）：每个 substituter 都要为每个缺失路径单独查一次 narinfo（404 也是一次 HTTP 往返），中科大 + 清华 + 官方源已覆盖「国内加速 + 官方兜底」；Nix 按 narinfo 的 `Priority` 选源、不做延迟测速，多列镜像不会自动变快，只多一轮查询。③ `nix.settings.connect-timeout = 10`：Lix 的默认值是 `0`（无限等待），镜像被墙/黑洞时每个缺失路径都会挂到内核 TCP 超时，表现为 nix 长时间卡住而不是快速跳过；`install.sh` 里的 `--option connect-timeout 60` 是给 flake 输入（GitHub tarball）的客户端参数，与镜像查询无关
- **anyrun 关闭 Desktop Actions 展开，消除「同一应用出现多条相似项」**（`home/common/anyrun/applications.ron`）：现象是搜 `firefox` 时同时出现 `Firefox` 与 `New Profile`（实际为 `Profile Manager`）一类条目。根因不是同一份 `.desktop` 被多个 `XDG_DATA_DIRS` 目录重复扫到——v25.12.0 的 `plugins/applications/src/scrubber.rs` 用 `format!("{}{}", name, icon)` 作 `HashMap` 键（不是 desktop ID、也不是文件路径），同名同图标的副本会被合并、`$XDG_DATA_HOME` 那轮最后处理并覆盖前者；真正的原因是 `desktop_actions: true`：插件把每个 `[Desktop Action …]` 段展开成独立条目（`name` 取动作的 `Name`，`icon` 与 `desc` 复用父条目，`is_action = true`），`lib.rs` 的 `get_matches` 又对 `is_action` 的分数 `*= 2`，这些动作行因此挤进 `max_entries: 6`，在敲应用名（`desc` 即父条目名，也参与打分）时与主条目并列显示。改为 `desktop_actions: false`；代价是失去 Firefox 的 New Window / New Private Window / Profile Manager 三个快捷项（nixpkgs 26.05 的 firefox 桌面文件由 `wrapper.nix` 的 `makeDesktopItem` 生成这三段）。没有走「用同名 `.desktop` 覆盖」这条路：插件不读 `Hidden`，`NoDisplay=true` 只是让该文件不被收录、不会顶掉已收录的系统条目，弱于它的过滤只能改源码或换启动器
- **修复 `/etc/nix/nix.conf` 里 `cache.nixos.org` 出现两次**（`modules/system/default.nix`）：根因不在本仓库。nixpkgs 锁定的 `9aa1957a` 里，`nixos/modules/config/nix.nix` 在 config 段以 `substituters = mkAfter [ "https://cache.nixos.org/" ];` 参与合并——`mkAfter` 等价 `mkOrder 1500`，**优先级仍是 100，不是 `mkDefault`**，而 `types.listOf types.str` 的合并语义是拼接，于是本仓库的 3 项与 nixpkgs 追加的 1 项拼成 4 项，官方源出现两次（其中一次带尾斜杠，两个字符串并不相等，因此 `lib/checks/cache-sync.sh` 这类按文件比对的检查也拦不住）。同一段里的 `trusted-public-keys = [ "cache.nixos.org-1:…" ]` 是普通定义，同样把我们的两个公钥拼成 3 项、`cache.nixos.org-1` 重复（功能无害，只是文件不干净）。修法：两处都换成 `lib.mkForce (...)`（priority 50 压掉 nixpkgs 的 priority-100 定义），`nixSubstituters` / `nixTrustedPublicKeys` 的非 null 分支与 `lib/cache.nix` fallback 保持不变；清单本身已含官方源，压掉默认项不会丢源。验证：`nix eval .#nixosConfigurations.demo.config.nix.settings.substituters --apply 'l: builtins.length l'` 由 4 变 3
- **安装期探测不再把官方源钉死在末尾，改为 2 倍阈值参与排序**（`scripts/lib/nix-cache.sh`）：原规则是「可达优先 → `time_total` 升序 → 官方 `cache.nixos.org` 恒定 append 到末尾」，这在海外/公司外网是纯负收益——两个国内镜像若不可达，每个缺失路径都要先各付一次 `connect-timeout`（10s）才轮到官方，而 Nix 没有「某个 substituter 整体不可用」的熔断，网络错误也不写负缓存，于是这个等待会按路径重复。新规则让官方参与同一套分组排序，但只有**官方比最快的可达镜像至少快 2 倍**（`official*2 <= fastest_mirror`）时才前置，否则仍排在可达镜像之后；官方不可达、或没有可达镜像（此时官方唯一可用，直接前置）也各有明确分支。2 倍的依据：`/nix-cache-info` 只有几百字节，`time_total` 主要体现 DNS + 握手 + RTT，**测不出 NAR 吞吐**，把「官方 RTT 略低」当成「更快」会让国内用户把跨境链路当提速（低 RTT、低带宽）；反过来官方明显更慢时它本来就该靠后，不需要额外规则。回落逻辑不变（无 curl / 全部失败 / 计数不一致 → 静态顺序），`NIX_CACHE_PROBE=off` 开关不变。**作用范围**：只影响 Live ISO 的 `/etc/nix/nix.conf`，部署后系统的顺序仍以 `lib/cache.nix` 的静态列表为准（注释已写明）。验证 23 项：官方 0.05 vs 镜像 0.30/0.50 → 前置；0.40 → 末尾；边界 0.15（正好一半）→ 前置、0.16 → 末尾；0.90 → 末尾；官方不可达 → 末尾；两镜像全不可达 → 官方前置；国内 0.03/0.05 vs 官方 0.25 → 顺序不变；原有 11 组回归全过
- **二进制缓存源支持按主机分档（cn / global）**（`lib/cache.nix`、`modules/system/default.nix`、`scripts/lib/host-config.sh`、`scripts/install{,_en}.sh`）：`lib/cache.nix` 新增 `substitutersGlobal = [ "https://cache.nixos.org" ]`（只留官方源），`trusted-public-keys` 两档共用（国内镜像都是官方源的反代，签名仍是官方私钥，global 档不需要额外公钥；分档会让公钥出现第三份副本）。模块新增 option `nixfiles.cache.region = "cn" | "global"`（默认 `cn`），`substituters` 的表达式改为三支：`global` → `substitutersGlobal`，否则 `nixSubstituters` 非 null → 用它，否则 `lib/cache.nix` 的 `substituters`。**关键取舍：走 option 而不是让主机直接覆盖 `nix.settings.substituters`** —— 该选项已有唯一的 `mkForce` 定义，主机侧再写一个 `mkForce` 在 `listOf` 上会**同优先级拼接**（`concatLists` 不报错）产生重复源；写普通定义又会被 `mkForce` 静默丢弃。option 路线保持"单一定义"，不必给优先级链引入 `mkOverride 60` 之类的第二个魔法数字。`install.sh` / `install_en.sh` 新增 `-R/--cache-region=cn|global`（默认 `cn`），仅当 `global` 且**正在生成/重写**主机配置时，由共享库 `host-config.sh` 往 `configuration.nix` 注入带注释的 `nixfiles.cache.region = "global";` 一行；`cn` 不写行（默认值，避免国内主机产生无意义 diff）；主机配置已存在且未加 `-f` 时不改文件，只 `warn` 打出可照抄的那一行。注入内容经模拟验证：位置在文件末尾 `}` 之前、两空格缩进的顶层属性、花括号/圆括号/引号配平。海外该不该用国内镜像的判定依据见 `docs/getting-started{,_en}.md` 的自检命令
- **`lib/cache.nix` 默认档字段改名 `substituters` → `substitutersCN`**（`lib/cache.nix`、`flake.nix`、`modules/system/default.nix`、`lib/checks/cache-sync.nix`、文档四份）：为与 `substitutersGlobal` 对称，档名显式带地区后缀，将来加第三档直接平铺、不必再给"默认档"改名。**无行为变化**——取值、顺序、合并方式、`nixfiles.cache.region` 的三支逻辑全部照旧，只是字段名变了。引用点全部同步：`lib/cache.nix` 定义与头部说明、`flake.nix` 的 `inherit (import ./lib/cache.nix) substitutersCN` 与 `specialArgs.nixSubstituters`、模块里 `(import ../../lib/cache.nix).substitutersCN`、`cache-sync.nix` 转发期望值的那一处，以及 `architecture{,_en}.md`、`faq{,_en}.md`、`getting-started{,_en}.md` 的示例与说明。**没有改的东西**：`nix.settings.substituters`、`/etc/nix/nix.conf` 里的 `substituters = …`、两份 setup-disk 降级 heredoc 中的同名键、`scripts/lib/nix-cache.sh` 的 `NIX_CACHE_SUBSTITUTERS` —— 那些是 Nix 设置名与本仓库自有变量，不是本字段。向后兼容：外部若有主机或脚本直接引用 `(import ./lib/cache.nix).substituters`，会报 attribute missing（`lib/cache.nix` 不是公开 API，仓库内已无残留；历史 CHANGELOG 条目按惯例不改）。验证：`cache-sync.sh` 用改名后的字段重新抽期望值跑正向（三处一致）、反向（交换前两项报错位、删一项报缺少）三组全过，改动脚本 `bash -n` 全 0
- **`lib/cache.nix` 恢复 `substituters` 作为兼容别名；`setup-disk{,_en}.sh` 透传 `-R/--cache-region`**（`lib/cache.nix`、两份 `setup-disk`、`getting-started{,_en}.md`）：① 别名用 `let cnSubstituters = [ … ]; in { substitutersCN = cnSubstituters; substituters = cnSubstituters; … }` 实现 —— 两个字段指向**同一个列表值**，不是复制；注释写明它只是旧名字的入口、内容永远等于国内档，新增档位时不要再往里塞内容。这样外部若有 `(import ./lib/cache.nix).substituters` 的旧引用不会因改名而报 attribute missing。② 装机流程此前无法指定档位：`setup-disk{,_en}.sh` 的 `INSTALL_ARGS` 是白名单，`-R` 会被丢弃。现在两个脚本都解析 `-R/--cache-region`、用 `validate_choice` 校验取值（`cn`/`global`），只有显式指定时才 `INSTALL_ARGS+=(-R "$CACHE_REGION")`（空值让 `install.sh` 用默认 `cn`），并在各自 `--help` 里补了两行说明。文档的命令行参数表同步加了一行 `-R, --cache-region`
- **README 中英互换命名，英文占裸名**（`README.md` ↔ `README_cn.md`；同步 `docs/architecture{,_en}.md`、`docs/glossary{,_en}.md`）：`git mv README.md README_cn.md` 之后 `git mv README_en.md README.md`（先释放目标名），使托管端首页默认渲染英文，中文那份改用 `_cn` 后缀。这与 `docs/` 的「中文裸名、英文 `_en`」构成**反向例外**：已在 architecture 目录树与 glossary 两处写明，避免后来者按 README 反推命名规则。两份 README 正文未改 —— 相对链接与页内锚点随内容走，只有 badge 组末尾各多一行；`README_en.md` 不留占位文件，旧 raw 链接按计划 404。全库 md 链接体检（24 个文件，含相对路径、页内锚点与 raw 形式）零悬空；两次移动在各自提交里被 git 识别为 100% rename
- **README 语言入口：最终改为 badge**（`README.md` / `README_cn.md`）：先后试过两种形式——① 在两份 README 顶部单独加一行居中链接；② 把链接挂进主标题、用 `<sub>` 小字（`English` ↔ `简体中文`）。两次实装后都回退（`3cbde8d`、`dc46fe0`），最终做成 badge：与现有 5 个 badge 同构的 shields 双色静态徽章（`style=flat-square&labelColor=1e1e1e`，message 色 `3d3d3d`），置于 badge 组末尾 —— 英文页写「简体中文」指向 `./README_cn.md`（UTF-8 百分号编码 `%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87`），中文页写 `English` 指向 `./README.md`，两边 HTML 结构逐字对称
- **`docs/` 下 9 对成对文档中英互换，裸名统一为英文**（`docs/` 全部 9 对、`docs/architecture{,_cn}.md`、`docs/glossary{,_cn}.md`、`docs/CHANGELOG{,_EN}.md` 的现行引用、两份 README、`lib/cache.nix`、`templates/host-template/configuration.nix`）：分两批改名 —— 先 `git mv X.md X_cn.md`（9 个），再 `git mv X_en.md X.md`（9 个），两批在各自提交里都是 100% rename、零行变更（路径互换若放在单次提交里必然显示为「修改 + 新增 + 删除」，故拆两步）。至此 `docs/` 与根目录 README 同规则：裸名 = 英文、`_cn` = 中文（变更日志未纳入这一批，随后单独互换，见下一条）。引用按语言分别处理，不做全局替换：`X_en.md` → `X.md`（英文目标现在就是裸名）；中文文档里的裸名 → `X_cn.md`；`architecture` 的目录树与文档表逐项对调并重排列宽；`glossary` 的中英互指改为 `glossary_cn.md`；两份 README 的 docs 链接分别更新（英文侧 `docs/*_en.md` → `docs/*`，中文侧 `docs/*` → `docs/*_cn`）；`lib/cache.nix` 与主机模板里的中文注释改指 `*_cn.md`。CHANGELOG 历史条目连同其中的旧文件名按惯例不动（英文变更日志里因此仍保留一条指向旧名的历史死链，属有意保留）。全库 24 个 md 复检：失效锚点 0，悬空链接仅上述历史死链 1 处
- **变更日志也纳入互换：`CHANGELOG.md` 为英文、`CHANGELOG_cn.md` 为中文**（两份变更日志、`docs/architecture{,_cn}.md`、`docs/glossary{,_cn}.md`、`docs/getting-started{,_cn}.md`、两份 README、`flake.nix` 头部注释）：先 `git mv CHANGELOG.md CHANGELOG_cn.md`、再 `git mv CHANGELOG_EN.md CHANGELOG.md`，两次都是 100% rename、零行变更。至此全库只剩一条命名规则 —— 裸名 = 英文、`_cn` = 中文（README、`docs/` 9 对、变更日志完全一致）；architecture 与 glossary 里原先记的「变更日志是唯一例外」「README 反向命名」两段说明随之收敛成这一条规则。引用按目标语言更新：`README_cn.md` 的变更日志入口改为 `CHANGELOG_cn.md`（其英文入口为 `CHANGELOG.md`）、英文 `getting-started` 指向 `CHANGELOG.md`、中文 `getting-started` 指向 `CHANGELOG_cn.md`、`flake.nix` 头部的中文注释按原意改指 `docs/CHANGELOG_cn.md`。历史条目里的旧文件名按惯例不动；这些条目的链接目标已改指当前文件名，因此不再保留指向 `getting-started_en.md` 的死链
- **`scripts/` 下 7 对脚本中英互换，裸名统一为英文**（14 个文件；`home/common/shell.nix`、`home/common/wallpaper-watcher.nix`、`flake.nix`、`lib/cache.nix`、`lib/checks/cache-sync.nix`、`scripts/lib/nix-cache.sh`、`home/**`、`modules/**`、`hosts/**`、`templates/**` 的注释，以及中文文档 40 处引用）：install / setup-disk / update / clean / wallpaper-color / wallpaper-watcher / lib/host-config 七对按「`X.sh` → `X_cn.sh`、`X_en.sh` → `X.sh`」互换；`scripts/lib/nix-cache.sh`、`scripts/check-combos.sh`、`lib/checks/cache-sync.sh` 三个单语言脚本保持原名（前者被两个 setup-disk 共用，加后缀会同时打断两条装机路径）。脚本互调按各自语言同步：`setup-disk_cn.sh` 的 `chmod` 与调用改为 `install_cn.sh`、`setup-disk.sh` 改为 `install.sh`，两个 install 的 `HOST_CONFIG_LIB` 分别指向 `host-config_cn.sh` / `host-config.sh`，`install_cn.sh` 末尾提示改为 `./scripts/update_cn.sh`。**运行时行为保持不变**：`home/common/shell.nix` 的 `readFile` 与 `home/common/wallpaper-watcher.nix` 的 `source` 显式指向 `*_cn.sh`，装机后 `wp-color` 与壁纸监听仍是中文版；后者落盘到 `~/.config` 的文件名仍是 `wallpaper-watcher.sh`，升级不会留下孤儿文件。文档按语言分别处理 —— 中文 40 处裸名加 `_cn`，英文 5 处 `_en` 去掉后缀（英文文档其余裸名引用因此第一次真正指向英文脚本）。历史条目里的旧文件名不动。验证：17 个脚本 `bash -n` 全过；脚本 / nix / md 三类 grep 无 `_en.sh` 残留；两条 Nix 引用路径在新名下存在性已核对。**随后调整**：Nix 侧这两条引用改成裸名（英文版），所以装机后 `wp-color` 的输出与壁纸切换通知变成**英文** —— 这是本次互换唯一可见的运行时变化；`~/.config` 里的落盘文件名仍是 `wallpaper-watcher.sh`，与 `source` 指向同一份英文脚本，不产生重复也不留孤儿文件；Nix 注释里的 `_cn.sh` 也一并改回裸名
- **`scripts/lib/nix-cache.sh` 拆成中英两份**（新增英文 `scripts/lib/nix-cache.sh`、原中文版改名 `nix-cache_cn.sh`；改 `scripts/setup-disk{,_cn}.sh` 的 source 与守卫、`lib/checks/cache-sync{,.sh,.nix}`、`lib/cache.nix`、`flake.nix`、`modules/system/default.nix`、`docs/{architecture,faq,getting-started}{,_cn}.md`）：先用 `git mv` 保留历史（100% rename），英文版是逐行对齐的重写 —— 函数名（`nix_cache_probe_substituters` / `nix_cache_write_live_conf`）、变量名、探测排序、2 倍阈值、回落分支、`NIX_CACHE_PROBE` 开关全部一致，只翻译注释、`info`/`warn`/`error` 文案与写进 `nix.conf` 的注释头。结构核对：两份各 2 个函数、125 行去注释代码、20 个 `if`，去注释后逐行 diff 仅剩消息字符串。`setup-disk_cn.sh` 改为 source/守卫 `nix-cache_cn.sh`，`setup-disk.sh` 保持 `nix-cache.sh`（现为英文版）。**顺带修掉一处检查失效**：`lib/checks/cache-sync.sh` 的 `FILES` 数组在上一次脚本改名时被误写成两份 `scripts/setup-disk.sh`（原本是 `setup-disk.sh` + `setup-disk_en.sh`），导致 `nix flake check` 实际只校验了同一个文件、中文版 heredoc 完全没被检查；已恢复为 `setup-disk.sh` + `setup-disk_cn.sh`。cache-sync 的匹配不依赖任何中文子串（只认 `<< 'NIXEOF'` 到行首 `NIXEOF` 的块，比较前剥掉 `#` 注释），因此英文 heredoc 天然兼容；回归 4 项全过（正向两份均通过、顺序错位、缺公钥、多镜像）。副作用：shell 侧清单副本由 1 份变 2 份，而 `cache-sync` 只覆盖两份 setup-disk 的 heredoc，两个 lib 里的清单仍需手工同步（文档措辞已从「shell 侧唯一副本」改为「两份之一」）
- **修复 checks 的路径 bug —— 首次真机求值才暴露**（`lib/checks/cache-sync.nix:18`）：`cache ? import ../../cache.nix` 从 `lib/checks/` 出发解析到仓库根目录的 `cache.nix`，而该文件并不存在（真实位置是 `lib/cache.nix`），于是 `nix flake check` 报 `Path 'cache.nix' does not exist in Git repository`。此前 checks 从未被真正求值：`nix build .#nixosConfigurations.<host>` 只读 `nixosConfigurations`，不触碰 `checks` 属性，所以 toplevel eval 一直是绿的，只有 checks 挂。改为 `../cache.nix` 后与 `flake.nix` 的 `./lib/cache.nix`、`modules/system/default.nix` 的 `../../lib/cache.nix` 指向同一文件。顺带核清 `lib/checks/` 其余可能出问题的地方：`root ? ../..`（指向仓库根，正确）、`bash ${./cache-sync.sh}`（同目录文件存在）、`niri.nix`/`hyprland.nix` 不含仓库路径引用、`pkgsFor` 由 `flake.nix` 直接传入 `nixpkgs.legacyPackages.${system}`；并确认没有误建 `lib/checks/cache.nix` 之类的影子文件
- **cache-sync 扩到两个 shell lib，清单副本不再靠手工同步**（`lib/checks/cache-sync.sh`、`lib/checks/cache-sync.nix`）：此前只比对两份 setup-disk 的降级 heredoc，而上一轮拆出中英两个 `nix-cache*.sh` 后，shell 侧清单变成两份没人校验的副本。新增 shell 变量解析：按 `NIX_CACHE_SUBSTITUTORS` / `NIX_CACHE_TRUSTED_PUBLIC_KEYS` 取值，支持 `"…"`、`'…'` 与裸值三种写法，支持行尾反斜杠续行，剥掉引号外的行尾注释；解析（`lib_tokens`）与比对（`compare_tokens`）拆开，heredoc 与 lib 共用同一套逐项比较与报错。**取不到就报错、绝不静默放行**：变量缺失/改名、重复定义、引号未闭合、取值为空各有一条专属消息；单引号、续行、行尾注释等合法写法变化仍然通过。比较语义不变：四个来源都与 `lib/cache.nix` 的 CN 档清单逐项比（顺序参与），两个 lib 靠「同期望值」传递地保证互相一致，global 档不参与、不会误报。**顺手抓到两个真问题**：① 中文 lib 的变量名一直拼作 `NIX_CACHE_SUBSTITUTERS`（应为 `SUBSTITUTORS`），与新英文 lib 不一致 —— 它自洽所以运行时没出事，但正是该检查要消灭的漂移，已统一为 `NIX_CACHE_SUBSTITUTORS`；② 重写过程中一度写成 `... | compare_tokens`，管道右侧在子 shell 里跑会丢掉 `FAILED` 标记，表现为「打印了 FAIL 却 exit 0」——静默通过的另一种形式，已改为进程替换/here-string。回归 14 项全过（正向 8 个字段 ok；heredoc 3 例与 lib 7 类反向；合法写法 2 例；文件缺失 1 例）

#### 文档
- **`docs/{getting-started,customize,architecture,faq,demo}{,_cn}.md` 同步语言/时区开关与「tty 无中文」**：getting-started 的 `setup-disk` 参数表新增 `-L/--locale` / `-Z/--timezone`、交互序列补「目标系统语言与时区」一步、生成后检查的 `grep` 加上 `nixfiles\.locale|time\.timeZone`；customize 新增第 7 节「换系统语言与时区」，写清 `nixfiles.locale` 联动的四项、英文界面 + 中文输入的两行写法、混排分类用 `i18n.extraLocaleSettings`（明确不要再写 `environment.variables.LANG/LC_*`）；architecture 的系统模块表与 `desktop.enableInputMethod` 示例改为「默认跟随 `nixfiles.locale`」；faq 的输入法小节把「默认开启」改为「默认跟随系统语言」，并新增「控制台（tty）为什么显示不了中文」——vconsole 无 fontconfig 式 fallback、`pkgs.unifont` 只装 `share/fonts`、`pkgs/uni-vga` 的 PSF 由拉丁/西里尔字形映射（`bdf2psf -s UniCyrX.sfm`）生成、因此本仓库有意不做 tty 中文；demo 文档补 `nixfiles.locale = "zh_CN"` 一行并说明它为何必须显式写。模板 `templates/host-template/configuration.nix` 同步新增两行注入示例与「`enableInputMethod` 由 `--locale` 决定」的说法（该文件与 `install.sh` 的实际输出必须一致，属仓库既有契约）
- **`docs/{architecture,faq}{,_en}.md` 对齐新的镜像结构**：镜像列表由 4 项改 3 项（去掉北外），示例从 `nixConfig` 改为 `lib/cache.nix` 本体，并写明「flake 的 `nixConfig` 与 outputs、模块 fallback 都 import 它，加镜像只改这一个文件」；补 `connect-timeout = 10` 与「为什么不再加镜像」（每个 substituter 每个缺失路径各查一次 narinfo、Nix 不测速）两段；`scripts/lib/nix-cache.sh` 的描述由「安装期写入」细化为「clone 仓库后 source 写入 Live 环境」，与代码一致
- **`docs/getting-started{,_en}.md` 新增「海外 / 公司外网：先确认镜像该不该用」**：给出并发探测三个源 `/nix-cache-info` 的 `curl` 命令（`-m 5`，打印 `remote_ip` / `time_connect` / `time_starttransfer` 并抓 `server`/`via`/`cf-ray` 等响应头），说明判读方式（`connect` 到了跨境量级、`remote_ip` 落在境内、响应头没有 CDN 痕迹 → 该镜像只会绕路），并强调 `nix-cache-info` 只有几百字节、**测不出带宽**；结论落到 `lib/cache.nix` 的 `substituters`（确定在国外就只留官方源，会两地跑就把官方放首位），同时点明安装期探测只重排 Live ISO 的 `nix.conf`、长期生效必须改 `lib/cache.nix`
- **`docs/getting-started{,_en}.md` 与 `docs/architecture{,_en}.md` 补 region 档位**：getting-started 的 `install.sh` 参数表加 `-R/--cache-region`，海外小节把「改哪一行」拆成两种落法（只这一台：`--cache-region=global` 或手写 `nixfiles.cache.region`；所有主机：改 `lib/cache.nix` 的 `substituters`），并说明 `cn` 是默认值、国内主机不必写；architecture 的镜像小节补两档结构、公钥为何不分档，以及「为什么必须走 option 而不能在主机里直接覆盖 `nix.settings.substituters`」（同优先级 `mkForce` 会拼接）

### 2026-12-27

#### 变更
- **fastfetch 徽标回到 sixel、缩小并拆出终端专用透明版**（`home/common/fastfetch.nix`、`.gite/assets/logo-term.svg`）：`logo.type` 定为 `sixel`，`source` 指向 `.gite/assets/logo-term.svg` 转出的 PNG（该 SVG 只有 9 个星形 `path`——没有渐变填充圆、也没有描边圆，背景全透明），`width` / `height` 由 26 × 13 字符格降到 18 × 8（约 158 × 155 像素，面积约 −57%；18:8 按 JetBrains Mono 11pt 的真实格比 0.6em : 1.32em ≈ 1 : 2.2 换算出方形），构建期 `rsvg-convert -w 768` 同步降到 `-w 512`。透明之所以成立，依据是 nixpkgs 26.05 锁定的 ImageMagick 7.1.2-35：其 `coders/sixel.c` 是自带编码器（不再依赖 libsixel），DCS 头固定写 `P2=1`（未绘制像素保持原样 = 透明），并把 alpha < 50% 的像素映射到 keycolor 索引后跳过（`sixel_encode_impl` 里 `pix != keycolor` 才置位），因此「IM 的 sixel 把透明像素写成黑色」这一 2023 年 libsixel 时代的结论（fastfetch #656）对该版本不再成立；foot 1.7+ 也支持 `P2=1` 的透明图元。中间曾改成 `logo.type = "chafa"` 字符画（透明同样成立、且随字号缩放），但真彩色与分辨率都受损，最终仍回到 sixel。徽标因此拆两份：`logo.svg` 保持原样（`#2C2A3A → #22202F` 径向渐变填充圆）继续供 README 使用——浅色页面上需要深色圆底托住 `#A5C9DA` / `#7FB7DF` 的浅蓝笔画；`logo-term.svg` 只留星形给终端。副作用：信息列起点由第 26 列左移到第 18 列（由 `width` 决定），觉得贴太近可调 `padding.right`；sixel 的物理尺寸按字符格像素换算，改字号或 `niri.outputScale` 时会随之变化，源图 512px 仍有余量

### 2026-12-25

#### 变更
- **新增锁屏快捷键与电源菜单锁屏项**（`modules/desktops/desktop.nix`、`home/common/niri.nix`、`home/common/niri-config.nix`、`home/common/hyprland.nix`、`home/common/rofi.nix`）：此前仓库完全没有锁屏入口（`rofi.nix` 注释还写着「未配置锁屏程序」），而 noctalia-shell 4.7.6 与 dms-shell 1.4.6 都自带锁屏（`WlSessionLock` + PAM）。新增系统选项 `desktop.lockCommand`（`types.str`，**用 attrset 查表**按 `desktop.shell` 取值：noctalia → `noctalia-shell ipc call lockScreen lock`，dms → `dms ipc call lock lock`，缺键时 `throw` 而非静默落默认值，日后新增 shell 档位会在求值期被拦下）；`niri.apps.lock` / `hyprland.apps.lock`（`nullOr str`，默认取该选项，`null` 时整条 bind 不生成）分别生成 `Mod+Escape` / `SUPER + ESCAPE`；rofi 电源菜单由「注销 / 重启 / 关机」扩为「锁屏 / 注销 / 重启 / 关机」，锁屏调用同一个 `desktop.lockCommand`，快捷键与菜单因此只有一个事实来源，也不需要安装 hyprlock / swaylock。IPC target/function 名来自包内源码核实（noctalia `Services/Control/IPCService.qml` 的 `target: "lockScreen"` / `function lock()`；DMS `quickshell/Modules/Lock/Lock.qml` 的 `target: "lock"` / `function lock()`）
- **Rofi 启动器可读性与版式修正**（`home/common/rofi/config.rasi`、`home/common/niri.nix`、`home/common/hyprland.nix`）：① 遮罩不透明度 `0.72 → 0.88`、`0.85 → 0.92`——原值下壁纸亮处主框合成色只有 `#5d5d69`，正文 `#cdd6f4` 仅 4.49:1，刚好卡在 WCAG AA 的 4.5:1 线下；② placeholder 与 `-mesg` 提示行改用新增的 `@subtext`（`#a6adc8`），原 `@muted`（`#6c7086`）在 `#181825` 上只有 3.59:1、压在遮罩上低至 2.26:1；③ 补 `element-text selected.normal/active { text-color: @background }` 兜底，避免选中态选择器未命中时回落到内建默认主题的白字（`#ffffff` on `#89b4fa` 仅 2.11:1）；④ 字体由 `JetBrainsMono Nerd Font 12` 换成 `Noto Sans Mono CJK SC 12`（缺字时回落 `Noto Sans CJK SC`，两者都由 `noto-fonts-cjk-sans` 提供），中英同族后行盒高度一致、基线不再抖动；⑤ `listview` 打开 `scrollbar` 并给出 6px 宽的 handle，`lines 8 → 6`、`window.width 900px → 720px`，左右视觉边距统一为 18px（左 `13 + 5`，右 `7 + 6 + 5`，加 2px 边框后与左侧 `imagebox padding 18` 对齐）；⑥ `mode-switcher` 改为 `enabled: false`——prompt 的内容就是 mode 显示名，隐藏标签栏后左上与左下不再重复显示 APPS；⑦ 启动命令加 `-p '搜索'` 与 `-mesg 'Enter 启动 · Esc 取消'`（`niri.apps.launcher` 默认值与 `SUPER + SPACE` 绑定），标题与底部提示改由 CLI 提供，电源菜单的 `-dmenu` 不受影响
- **启动器换成 anyrun，rofi 转为回退后端**（`home/common/anyrun.nix`、`home/common/anyrun/{config.ron,style.css,applications.ron}`、`home/common/{niri,hyprland,niri-config,lite,theme-gtk}.nix`、`home/hosts/demo.nix`）：新增 Wayland 原生启动器 anyrun（nixpkgs 26.05 里是 25.12.0，配置为 RON + GTK4 CSS）。核心理由是「每个条目要在名字下面带一行说明」——rofi 1.7 的 listview 行高是全局单一值、行内文本单行加省略号，做不到第二行；anyrun 的 match 本身就是垂直 `[title, description]`，打开 `applications.ron` 的 `hide_description: false` 即可。`style.css` 对齐现有 rofi 主题（Catppuccin Mocha、720px、10px 圆角、2px 强调色边框、选中行实心 `#89b4fa` + 深色字、副标题继承 state 颜色），`config.ron` 把弹窗放在屏幕高度 30% 处（`y: Fraction(0.3)`，比居中更靠上），插件 `libapplications.so` 由 `anyrun.nix` 从 `${pkgs.anyrun}/lib` 软链到 `~/.config/anyrun/plugins/`（路径由 pkgs 派生，非硬编码）。新增 `niri.apps.launcherBackend` / `hyprland.apps.launcherBackend`（enum `rofi` / `anyrun`，默认 `anyrun`；显式写 `apps.launcher` 时以它为准），`lite.nix` 同步 import `anyrun.nix`，避免精简主机出现「后端是 anyrun 但 PATH 里没有 anyrun」的静默失败。另修 `theme-gtk.nix` 里指向 `gnome-themes-extra` 的 `gtk4.theme`——该包只有 gtk-3.0，GTK4 程序每次启动都报 `Failed to import …/gtk-4.0/gtk.css` 后回落内建 Adwaita，删掉这段无效 import 后警告消失、GTK3 外观不变；`anyrun daemon` 由 niri 的 `spawn-at-startup` / Hyprland 的 `exec_cmd` 在 anyrun 后端下拉起，否则会退化为 standalone 模式（剪贴板不可用、启动更慢并告警）
- **fastfetch 徽标换成 hl4w logo（sixel 真彩）**（`home/common/fastfetch.nix`）：`logo.type` 由 `builtin`（NixOS 雪花）改为 `sixel`，`source` 指向仓库徽标 `.gite/assets/logo.svg` 在构建期经 `rsvg-convert -w 768` 转出的 PNG（fastfetch 的图片 logo 只吃位图、不解析 SVG，PNG 由 `pkgs.runCommand` 落 store，徽标仍只有 SVG 一份源）；`width: 26` / `height: 13` 字符格，按字符格高≈宽×2 换算还原 1:1 方形，`padding` 保持 top 1 / right 2。sixel 需要终端支持（foot 1.17+ 可以；kitty / wezterm 走另一套图形协议，会只剩信息列）。首版误用 `pkgs.rsvg-convert`——nixpkgs 26.05 没有这个属性（求值报 `attribute 'rsvg-convert' missing`），已改为 `pkgs.librsvg`，其 `mainProgram` 正是 `bin/rsvg-convert`（librsvg 2.62.4）
- **电源项进 anyrun 搜索**（`home/common/anyrun.nix`、`docs/shortcuts{,_en}.md`）：新增 `powerEntries`，用 `xdg.dataFile` 往 `~/.local/share/applications/` 落四个 `.desktop`（`power-{lock,logout,reboot,shutdown}.desktop`，`Name`/`Comment` 中文、`Icon` 用标准 freedesktop 名），Mod+Space 的 applications 插件因此能直接搜到「锁屏 / 注销 / 重启 / 关机」；Mod+P 的 `powermenu` 保持原样，两条入口并存。锁屏仍取 `desktop.lockCommand`（与键位、powermenu 同源），注销用 `sh -c "loginctl terminate-user $USER"`，重启/关机走 `pkgs.systemd` 的 `systemctl`。收录条件按 v25.12.0 源码核实：`plugins/applications/src/scrubber.rs` 先扫 `$XDG_DATA_DIRS/*/applications` 再用 `$XDG_DATA_HOME`（缺省 `~/.local/share`）覆盖、只收 `Type=Application`、`NoDisplay` 缺省收录而 `true` 跳过、标题取 `Name`、说明取 `Comment`；`plugins/applications/src/lib.rs` 的 handler 抹掉 `%f/%u` 等字段码后整串交给 `sh -c`。`xdg.dataFile` 落在 `xdg.dataHome`，HM `modules/misc/xdg.nix` 里是无条件 `home.file`，因此与 `xdg.enable` 是否开启无关。Exec 的引号从单引号改成双引号——Desktop Entry 规范的 Exec 只认双引号与反斜杠转义，单引号在按规范解析的启动器里不会被剥离。四条还都写了 `Keywords`（分号分隔、以分号结尾，如 `reboot;restart;`）——applications 插件的模糊匹配同时看 `Name` / `Comment` / `Keywords`，中文名因此也能用英文词搜到。另修正文件头里「默认仍是 rofi」「电源菜单仍走 rofi -dmenu」两处过期注释
- **版本号规则写进 flake.nix 头部**（`flake.nix`、`home/common/niri.nix`、`home/common/niri-config.nix`）：把此前只存在于习惯里的约定显式化为规则块——`v0.1.NN` ⇔ NixOS `26.NN`，第二段就是所锁定的发布代而非仓库补丁号（`26.05` 写作 `v0.1.5`，不补前导零）；本版本锁定 `nixos-26.05` → `v0.1.5`，下一代 `nixos-26.11` → `v0.1.11`；NixOS 按 5 月 / 11 月双轨发布，26.04 与 26.10 都不是发布代，因此 `v0.1.4` 与 `v0.1.10` 空缺；`v0.1.1`–`v0.1.3` 是规则确立前打的 tag，不代表任何发布代。同时声明该处为唯一事实来源、文档头只引用不改写。同批厘清 `26.04` 与 `26.05` 各自的所指：niri 走年月式版本号，`26.04` 是 niri 自身的版本（`geometry-corner-radius` 自 niri 0.1.6、`background-effect` 自 niri 26.04 起支持），这类表述保留 `26.04`，只在 `niri.nix` 的 `cornerRadius` 说明和 `niri-config.nix` 的窗口圆角注释里补上 `niri` 限定词，避免被读成 nixpkgs 锁定代；真正写错的是 `niri-config.nix` 里「flake 锁定的 nixpkgs 即 26.04」——nixpkgs 锁定代是 `26.05`（niri 26.04 由该代提供），已改正

#### 文档
- **`docs/shortcuts{,_en}.md`**：Niri 表与 Hyprland 表各补一行锁屏（`Mod + Escape` / `Super + Escape`，注明 `apps.lock` 可设 null 关闭、DMS 主机命令不同）；电源菜单说明由三项改四项，并注明命令来自 `desktop.lockCommand`、与快捷键同源、不依赖 hyprlock / swaylock
- **`docs/{customize,faq,architecture,glossary}{,_en}.md` 补齐锁屏与鼠标跟随**：定制指南速查表新增两行并新增第 6 节，写明 `desktop.lockCommand` 是可覆盖选项（默认按 `desktop.shell` 派生，与 `Mod + Escape` / `Super + Escape` 及 rofi 电源菜单同源，不装 hyprlock / swaylock），以及 `niri.focusFollowsMouse` / `hyprland.followMouse` 默认关闭、在 `home/hosts/<host>.nix` 显式打开（范例 `home/hosts/demo.nix:49`；`install.sh` 生成的主机不写这两个选项）；FAQ 的 Hyprland / Niri 小节补一句指针；架构说明的系统模块表补 `desktop.lockCommand`，`rofi.nix` 电源菜单改为四项，两个 WM 模块说明补默认值，桌面配置模块示例补 `lockCommand` 与选项说明；术语表新增「锁屏」「锁屏命令」「鼠标跟随聚焦」三条
- **`docs/shortcuts{,_en}.md` 同步 Rofi 启动器的命令与外观**：Niri / Hyprland 两张基础表的启动器命令补全为 `-p '搜索' -mesg 'Enter 启动 · Esc 取消'`；Rofi 小节的外观描述由「900px / 8 行 / 左侧输入框与模式切换」改为「720px / 6 行 / 左栏只剩搜索卡片、模式标签已隐藏、条目溢出时出现滚动条」，遮罩数值同步为 `0.88` / `0.92`，并注明标签栏隐藏后仍可用 `kb-mode-next` / `kb-mode-previous` 切换、`-p` / `-mesg` 不影响电源菜单的 `-dmenu`
- **`docs/{shortcuts,architecture,customize}{,_en}.md` 对齐 anyrun 启动器**：快捷键表里 Niri / Hyprland 两条启动器命令改为 `anyrun`（`spawn-sh "anyrun"` / `hl.dsp.exec_cmd("anyrun")`），并注明只有 `launcherBackend = "rofi"` 时才是原来的 `rofi -show drun …`；「Rofi 启动器」小节改名为「启动器」，拆成 anyrun（默认：720px、屏幕 30% 处、图标 + 名称 + 下一行说明、`applications` 插件、无 `-p` / `-mesg`）与 rofi（回退态：原有的外观 / 壁纸背景 / 遮罩 / 模组描述），电源菜单单独成段并说明它始终走 `rofi -dmenu`、与启动器后端无关；架构说明的 `home/common` 目录树补 `anyrun.nix` 与 `anyrun/`（含三份配置文件），模块表新增 `anyrun.nix` 一行并把 `default.nix` / `lite.nix` 的 import 清单补上 anyrun；定制指南速查表新增「换启动器 / 关掉 anyrun 说明行」，第 6 节写明 `launcherBackend`（默认 anyrun、显式 `apps.launcher` 优先）、说明行开关 `hide_description`、位置 `config.ron` 的 `y`
- **`docs/{architecture,shortcuts}{,_en}.md` 文档头补版本号规则**：architecture 头由「与 flake.nix 保持一致」扩为「锁定 NixOS 26.05；版本号规则 `v0.1.NN` ⇔ NixOS `26.NN`」；shortcuts（历史漂移点，曾比 flake 高一个小版本）由裸版本号改为「锁定 NixOS 26.05；版本号规则以 flake.nix 头部注释为准」。两个页面都不再各自持有规则，避免再次漂移
- **`docs/glossary{,_en}.md` 书写规范新增三条**：仓库版本号与 NixOS 发布代绑定的定义（第二段是发布代、不是补丁号）；版本号空档的唯一解释（26.04 / 26.10 非发布代 → `v0.1.4` / `v0.1.10` 空缺，`v0.1.1`–`v0.1.3` 为规则确立前的 tag）；事实源归属（flake.nix 头部注释）
- **`docs/CHANGELOG{,_EN}.md` 补发布节点与版本约定**：顶部约定由「版本号不变时按日期开小节」改为「版本号随所锁定的 NixOS 代走，同代内冻结，冻结期按日期开小节」；补回缺失的 `## [v0.1.5] - 2026-12-24` 发布标题与一句摘要（此前 v0.1.0 之后的版本只有日期小节，没有发布节点）

### 2026-12-24

#### 变更
- **项目版本升至 `v0.1.5`**：`flake.nix` 头部 `# Version` 同步为 `v0.1.5`；`docs/architecture{,_en}.md` 头部改回显式版本号并注明「与 flake.nix 头部注释保持一致」；`docs/shortcuts{,_en}.md` 头部由漂移的 `v0.1.1` 修正为 `v0.1.5`（此前它比 flake 的 `v0.1.0` 高一个小版本）

#### 移除
- **删除安装指南 HTML 页面**（`hl4w-install/index.html`、`hl4w-install/index_en.html`，随后整个 `hl4w-install/` 目录连同残留的空目录一并删除）：该页停留在 2026-12-17 的「三种安装方式」版本，与代码已经脱节——仍在讲方式三 `install-disk.sh` / disko、「传统 BIOS 暂不支持」、`configType = "hyprlang"`、手动 `wowtype-config --add-to-group`，且 `setup-disk.sh` 参数表漏了 `-f` / `-r`。安装文档收敛为 Markdown 单一来源
- **删除 `scripts/setup-direnv.sh` / `setup-direnv_en.sh` 与 Makefile 的 `setup-direnv` 目标**：全库核查确认它从未被任何流程调用——`install.sh` / `setup-disk.sh` / `update.sh` / `clean.sh` 都不引用它，脚本之间也不调用 `make`，而仓库根本没有 CI（`.gitea/` 下只有 Issue 模板，无 workflows）。脚本前提也不成立：`flake.nix` 未导出 `devShells`，`.envrc` 的 `use flake` 无可加载环境；脚本注释声称的 `programs.direnv.enable` 声明式 hook 在 `home/` 与 `modules/` 中并不存在。`.envrc` 与 `.gitignore` 的 `.direnv/` 条目保留
- **清理 direnv 残留**：删除仓库根目录 `.envrc`（唯一内容 `use flake`，因 `flake.nix` 无 `devShells` 而无可加载环境），`.gitignore` 去掉 `# Direnv` / `.direnv/` / `.envrc.local` 三行
- **删除 `Makefile`**：全库核查无任何实质依赖——`scripts/` 下所有脚本都不调用 `make`（命中的 `make` 全是英文注释里的动词），`.gitea/` 无 workflow，`flake.nix` / `home/` / `modules/` 均不引用；仅上一轮新增的 README 表格提到过它（已一并删除）。代价是失去 `make build/switch/update/clean` 四个便捷入口，等价命令直接写 `nix build` / `nixos-rebuild switch` / `nix flake update` / `nix store gc`

#### 文档
- **新增 `docs/getting-started{,_en}.md`**：安装入口页，结构为「这页怎么用 / 开始前的检查 / 选哪条路径 / 路径 A 全新装机 / 路径 B 已有 NixOS / 虚拟机快速体验 / 装完怎么确认成功 / 首次登录后必做 / 失败了看哪里（按阶段分诊）/ 常见误解 / 下一步」。承接 HTML 中 md 尚未覆盖的内容：前置条件（NixOS 26.05、仅 x86_64、必须 UEFI、磁盘 ≥ 20 GiB、装机全程联网 + `nmtui` 连 WiFi、需要 root shell）、`setup-disk.sh` 完整参数表（`-T/-W/-S/-e/-y/-f/-r` 及默认值）、清理复检失败与「装一半失败先 `wipefs -a` 重跑」的处置
- **README 中英**：文档导航新增「快速上手」与「术语表」两行；「快速安装」压缩为两条最短路径 + 指向新页，保留 UEFI 引导与登录密码两条关键提示，已迁入新页的「两种方式对照」表与 `disk.device` 说明从 README 移除
- **`docs/demo{,_en}.md`**：三个 hypervisor 的步骤原先从「一键装机」直接跳到「重启后验证」，现补上漏掉的 `cd /mnt/etc/nixos && sudo nixos-install --flake .#demo` 与 `reboot`，并把原来的「部署」一步改成「以后改了配置再部署」；英文页的脚本名同步为 `setup-disk_en.sh`
- **README 正文去版本号**：`NixOS 26.05 ISO` 改为 `NixOS ISO（当前 nixpkgs 稳定版）`，正文不再指明版本；状态徽章仍保留 `NixOS-26.05`
- **`docs/faq{,_en}.md` 安装章节对齐代码**：`sudo ./scripts/setup-disk.sh` → `sudo bash ./scripts/setup-disk.sh`（两个脚本入库权限是 `100644`，无执行位）；删掉「由 `nix flake check` 验证语法」的错误说法（实际是 `nix eval --raw …toplevel.drvPath`，120s 超时且失败只告警；`nix flake check --no-build` 仅在该脚本交互确认后执行）；「再克隆一次覆盖旧仓库」改为「已有 `.git` 时 `git pull --ff-only`」；交互顺序补全为 11 项（含初始登录密码），并删掉「生成硬件配置并部署」；`-y` 非交互示例补 `-Q`（新建主机缺它直接报错）；`desktop.shell` 示例的 `//` 注释改为 `#`
- **`docs/migration{,_en}.md`**：步骤 4 不再要求把 `device` 改成 LVM 路径——`nixos-generate-config` 生成的是 `/dev/disk/by-uuid/…`，`/dev/vg/root` 只是同一逻辑卷的另一种写法，改写反而会破坏可用配置；步骤 7 与步骤 8 是重复的同一条 `nixos-rebuild switch`，已合并；步骤 2/3 的 `sudo bash` 与交互顺序同上修正
- **`docs/architecture{,_en}.md`**：`efi → systemd-boot，bios → grub` 改为「bios 分支被 `modules/boot/default.nix` 的普通定义（`grub.enable = false`）覆盖，实际只支持 UEFI」；`fileSystems` 来源区分 `hosts/demo/`（`disk-*.nix`，by-label）与真实主机（生成的 `hardware-configuration.nix`，by-uuid）；初始安装的命令补 `bash`、调用链顺序按 `install.sh` 实际执行次序重写
- **`templates/host-template/configuration.nix`**：补上 `password` 字段（`install.sh` 必写：有密码写明文、无密码写 `null`，漏掉会让新账号被锁成 `!`）；去掉与快速上手冲突的「路径 A / 路径 B」命名，改称「推荐（脚本）/ 手写」；README 指路改为 `docs/getting-started.md` 路径 B
- **安装步骤收敛**：faq / migration / architecture 三处的重复装机步骤压成命令骨架 + 链接[快速上手](getting-started_cn.md)，参数表与分诊只在快速上手维护一份
- **注释语法与版本号表述统一**：faq{,_en} 剩余的 `//` 伪注释（主题切换、镜像列表、Qt 包前缀对比、输入法环境变量自检）改为 `#`；architecture{,_en} 头部不再写 `v0.1.1`（与 `flake.nix` 的 `v0.1.0` 冲突），改为指向 `flake.nix` 头部注释，避免日后再次漂移
- **`docs/glossary{,_en}.md`**：版本号书写规范的示例由具体版本 `v0.1.0` 改为占位符 `vX.Y.Z`，保留「小写 v + 三段式」的规范含义，避免示例值被误读成当前版本
- **`docs/faq{,_en}.md` 补齐中文缺失小节**：中文页补入英文页独有的「如何定制 shell？」（共用设置在 `home/common/shell.nix`，单机覆盖写在 `home/hosts/`），两页小节数恢复一致
- **`docs/CHANGELOG.md` 补回发布标题**：中文页缺 `## [v0.1.0] - 2026-12-01` 及其摘要（英文页原有），版本节点现已对齐；`docs/architecture.md` 目录树的 `host-template` 展开为 `configuration.nix` 两行，与英文页同构（两页 34 个标题一一对应，剩余行数差全部来自英文段落换行）
- **`docs/architecture{,_en}.md` 壁纸归属校准**：壁纸目录与 Noctalia 的 `wallpaper.directory` 由「HM activation 播种」改为「由 `home.file` 在 activation 时投递」（`home/common/shell.nix:21-22`），选项定义位置标到 `home/common/shell-noctalia.nix:31`
- **`docs/getting-started{,_en}.md` 校准与扩充**：加密询问条件改为「没传 `-y` 且没传 `-e` 才问，stdin 非终端时读不到输入按不加密继续」——`setup-disk.sh` 只由 `-y` 置 `NON_INTERACTIVE`，脚本内没有 TTY 检测；「下一步」由 3 条 bullet 改为 9 行「你想做什么 → 去哪一节」索引表，分流到 FAQ 各小节、`shortcuts`、`hardware-compatibility`、`architecture`、`migration`、`CHANGELOG`，并修正英文页原先指向 `faq.md` / `demo.md` 的跨语言链接
- **README{,_en} 快速安装标注「速查」**：明确「参数与交互细节以快速上手为准」，路径 A 的密码提示补上非交互（`-y`）必须用 `-Q` / `INITIAL_PASSWORD`，否则脚本直接报错退出

- **新增 `docs/customize{,_en}.md` 定制指南**：装完系统之后按任务查——「改完怎么生效 / 装命令行工具（五种落点，含用 `nix shell` 先试）/ 装图形应用（前置条件：该主机的 `home/hosts/<host>.nix` 必须 import `apps.nix`，demo 与 server 都没有）/ 跑后台服务（登录前的系统服务三层落点 vs 登录后的 `systemd.user.services`，`lib.mkOption` + `lib.mkIf` 最小骨架，并明确本仓库不用 `mkEnableOption`）/ 换默认编辑器（`editor.nix` + `git.nix` + `shell.nix` 三处联动）/ 只给某台主机加东西（三条 option 判据与 `mkDefault`/`mkForce` 覆盖优先级）」。README{,_en} 与 architecture{,_en} 的文档清单同步加入两页，getting-started{,_en} 的「下一步」索引新增一行指向该页
- **`docs/faq{,_en}.md` 收编功能入口速查**：原「添加 / 修改功能入口速查」表、包层级表、Docker 步骤与添加包代码示例压成 3 行指针，Docker 详细步骤移入定制指南第 3 节。随表删除与代码不符的说法：`system.packages`（真实选项是 `environment.systemPackages`）、用户级包「由 `home-manager switch` 单独控制」（本仓库不导出 `homeConfigurations`）；蓝牙改用真实选项 `hardware.bluetooth.enable`，并注明 `modules/hardware/bluetooth.nix` 只由 `install.sh` 生成的 laptop 主机 import。字体小节保留
- **`docs/architecture{,_en}.md` 删除「包分类」表**：该表与模块职责表、原 FAQ 入口表三处重复，且是一份手抄的包清单快照。现改为一句指向定制指南的指针，包清单只在代码里维护一份

- **标注桌面组合的验证状态**：README 组件表、`getting-started` 的路径选择说明、`customize` 的速查表都按组合写明——Niri + Noctalia、Niri + DMS 有真机验证记录，Hyprland + Noctalia、Hyprland + DMS 可用但未验证；并注明 `lib/checks` 的 `hyprland-config` / `niri-config` 只是静态校验（`Hyprland --verify-config`，沙箱内降级 `luac -p`），不等于运行验证

> 说明：Makefile 与 `setup-direnv.sh` 的使用说明曾在本日短暂补充（README 表格 + architecture「本地开发环境」小节），随两个入口在同一日内移除，故不再单独列为新增——终态文档不含任何 Makefile / direnv 内容。

### 2026-12-22

#### 移除
- **移除 disko 安装路线**（删除 `lib/disk-layout.nix`、`scripts/install-disk.sh`、`scripts/install-disk-bootstrap.sh`、`scripts/lib/nix-cache{,_en}.sh`；`flake.nix` 去掉 `diskoConfigurations` 输出与 `hostsWithDisk`）：disko 声明式安装在真机上反复卡在 LVM/残留清理与 `builtins.getFlake` 求值（`unexpected end-of-file`），且该链路此前**从未完整跑通过一遍**。安装路径收敛为脚本式 `setup-disk.sh`，只保留一条分区实现
- **`disk.*` 回到运行时职责**（`modules/hardware/disk-layout.nix`）：删除仅为 disko 服务的 `layout` / `vgName` / `lvSwapName` / `lvRootName` / `minSizeGiB` 与 LVM swap 派生，只保留 `device` / `espSize` / `rootFsType` / `swapMode`（`none`/`swapfile`）/ `swapSize` / `bootMode` / `labelPrefix` / `encrypted`，用途明确为「派生引导与 swapfile」
- **`install.sh` / `install_en.sh` 去掉 `--skip-hardware`**：该开关只服务「分区前不探测硬件」的 disko 流程，唯一消费者消失后连同帮助文本一并移除
- **文档同步**：README 中英删除方式三章节，对照表从三列改两列；architecture 中英把 disko 章节改为「不使用 disko」的说明并保留 `disk.*` 的职责边界

#### 功能改进
- **弱网加固**（`install.sh` / `install_en.sh` 的 `NIX` 数组）：统一加 `--option connect-timeout 60 --option download-attempts 5`。默认 15s 连接超时下，`wowtype` 的 github tarball 在弱网必然重试 5 次后失败，表现为 eval 阶段报错
- **`WOWTYPE_SRC=/path` 离线覆盖**（`install{,_en}.sh` + `setup-disk{,_en}.sh`）：用 `--override-input wowtype path:$WOWTYPE_SRC` 替代 flake 输入。flake 输入的缓存键是 `narHash`，curl 下来的 tar.gz 不会被识别，只有 `--override-input` 能让预下载真正生效。`setup-disk.sh` 会把同一覆盖写进收尾的 `nixos-install` 提示，两阶段都不再访问 github；文档注明需 `sudo env WOWTYPE_SRC=...`（`sudo` 默认清空环境变量）
- **修正 `setup-disk_en.sh` 调用错脚本**：原为 `./scripts/install.sh`（会给出中文交互），改为 `./scripts/install_en.sh`
- **安装期内网缓存**（`scripts/lib/nix-cache{,_en}.sh` 新增；`scripts/install-disk.sh` 接入）：方式三此前既不写 `/etc/nix/nix.conf`，`nixos-install` 也不带任何 `--option`，因此 **全程只走 `cache.nixos.org`**，内网缓存完全没被用上。现在在**首次 nix 下载之前**注入内网缓存、国内镜像与签名公钥并重启 daemon，`nix eval` / `nix run nixpkgs#disko` / `nixos-install` 一并生效；写入失败直接致命，避免静默退化成极慢路径。库内实现沿用 overlayfs 的 `rm -f`（whiteout）+ tmpfs 兜底，绕开 Live ISO 根只读导致的 `Read-only file system`
- **flake nixConfig 改追加语义**（`flake.nix`）：`substituters` → `extra-substituters`，并新增 `extra-trusted-public-keys`。覆盖语义会静默丢掉用户自建的缓存（公司内部 cache、其他 cachix），追加语义只在其后叠加。注释同时写明：这两项仅在 `accept-flake-config` 为真时生效，安装期真正决定下载源的是 `/etc/nix/nix.conf`
- **取值来源三处对齐**：`flake.nix` 的 `nixConfig.extra-*`、`scripts/lib/nix-cache.sh`、`scripts/setup-disk{,_en}.sh` 的内联实现 —— 后者在 clone 仓库**之前**就要写配置，此时 `scripts/lib/` 尚不存在，无法 source，故保留内联并注明必须同步

#### 文档
- `docs/architecture{,_en}.md` 的 `nixConfig` 示例同步为 `extra-substituters` + `extra-trusted-public-keys`，并补充"flake 配置需 `accept-flake-config` 才生效、安装期实际用的是 `/etc/nix/nix.conf`"的说明

### 2026-12-17

#### 功能改进
- **通用磁盘安装参数**（`modules/hardware/disk-layout.nix`，新增）：与桌面无关的 `disk.*` option（`device` / `espSize` / `rootFsType` / `swapMode` / `swapSize` / `bootMode` / `labelPrefix` / `minSizeGiB` / `encrypted`），据此以 `mkDefault` 派生引导（efi → systemd-boot，bios → grub）与 swapfile。`device` 的说明明确推荐 `/dev/disk/by-id/...`，virtio 无序列号时用 `/dev/disk/by-path/...`，`/dev/vda` 仅限一次性 VM
- **disko 安装侧声明**（`lib/disk-layout.nix` 新增；`flake.nix` 新增 `disko` 输入与 `diskoConfigurations` 输出）：纯函数把 `disk.*` 转成 `disko.devices`，EFI 建 ESP + root、BIOS 只建 root，分区名固定 `<labelPrefix>-BOOT` / `<labelPrefix>-ROOT`；输出按 `hostNames` 遍历，只对声明了 `disk.device` 的主机产出，其余跳过并 `lib.warn`（与 `lib/checks` 处理非桌面主机的风格一致）
- **通用安装脚本**（`scripts/install-disk.sh`，新增）：`install-disk.sh <host>` 从 eval 读取设备、列出候选盘（过滤 `TYPE≠disk` / `RM=1` / `TRAN=usb`）、校验输入与配置一致、容量下限、`/mnt` 挂载 / swap / `wipefs -n` 复检、`by-partlabel` 重名冲突扫描、装前装后 `lsblk` 快照 diff、要求输入 `ERASE <device>`，最后执行 `disko --mode destroy,format,mount` + `nixos-install`

- **方式三入口修正**（`scripts/install-disk.sh` 重写 + `scripts/install-disk-bootstrap.sh` 新增）：原来把仓库 clone 到 `/mnt/etc/nixos` 再让脚本以该目录为 `FLAKE_DIR`，是鸡生蛋（该目录由 disko 格式化挂载后才存在）。现在：`FLAKE_DIR` 从 `$0` 推导仓库根；新增「仓库不能位于 `/mnt` 之下」守卫；`git add -A` 提到所有 `nix eval` 之前；缺主机配置时交互生成骨架（复用 `install.sh`）并写入 `hosts/<h>/disk.nix`；disko 之后补 `nixos-generate-config --root /mnt`、`git add` 与复制到 `/mnt/etc/nixos`；新增 `RESUME=1` 在分区完成后跳过 disko 继续安装。入口形态对齐方式一：`curl -o` + `sudo bash`
- **文件系统卷标**（`lib/disk-layout.nix`）：disko 的 filesystem 类型没有 `label` 选项，`mkfs` 也不会自动打卷标，因此显式传 `extraArgs = [ "-L" "nixos" ]`（root）与 `[ "-n" "BOOT" ]`（ESP，vfat 用 `-n`），保证与运行时 `disk-*.nix` 的 `by-label` 匹配；否则 `install-disk.sh` 装出的系统会在 stage-1 挂根失败
- **三种部署方式成文**（README / architecture 中英）：方式一 `setup-disk.sh`、方式二 `install.sh`、方式三 `install-disk.sh`（disko），并给出对照表（谁分区 / 谁提供 `fileSystems` / 根分区靠什么标识 / 失败如何回滚），明确方式三不影响前两者

#### 文档
- README 中英三种安装方式统一为「① 获取 → ② 执行 → ③ 收尾」三段结构：方式一改用 `sudo bash setup-disk.sh`（curl 产物是 644，省掉 `chmod +x`）；方式二保留 `git clone` 并补充收尾提示 `sudo chown -R "$USER" ~/nixfiles`（`install.sh` 无 `SUDO_USER` 感知、用 sudo 运行会留下 root 所有的文件，之后普通用户 `git add/commit` 会报 permission denied）；方式三编号与另外两种对齐
- 文档全局扫平：`hl4w-install/index{,_en}.html`、`docs/demo.md`、`docs/architecture{,_en}.md`、README「快速开始」中残留的 `chmod +x` + `./脚本` 写法统一为 `sudo bash`；示例组合由 `hyprland + dms` 更新为当前默认 `niri + noctalia`；**修正 `-c` 参数错误** —— 安装页示例里 `setup-disk.sh -c`（跳过加密）在脚本中并不存在，实际为 `-e/--crypto` 启用 LUKS2（默认不加密），示例与参数表一并改正

#### 说明
- Step A 只覆盖安装侧：运行时 `fileSystems` 仍由 `modules/hardware/disk-auto.nix` / `disk-*.nix` 提供（`by-label`），`nixosConfigurations.demo` 的求值结果不变；`install.sh` 的配置生成逻辑与 `setup-disk*.sh` 均未改动

### 2026-12-16

#### 功能改进
- **焦点跟随鼠标**（niri + Hyprland 双侧）：`home/common/niri-config.nix` 新增 `focusFollowsMouse` / `focusFollowsMouseMaxScroll` 参数，按条件生成 `input { focus-follows-mouse max-scroll-amount="…" }`（**不写 `outputs-only`**，锁定的 niri 版本无此字段）；`home/common/niri.nix` 暴露 `niri.focusFollowsMouse`（默认 `false`）/ `niri.focusFollowsMouseMaxScroll`（默认 `"0%"`）；`home/common/hyprland.nix` 新增 `hyprland.followMouse`（int，默认 `0`）映射到 `input.follow_mouse`。两侧语义不同（niri 是布尔开关，Hyprland 是 0/1/2/3 四档），故意不合并成同一个 option
- **nemo 鼠标侧键导航**（`home/common/apps.nix` + `modules/desktops/desktop.nix`）：`dconf.settings."org/nemo/preferences".mouse-use-extra-buttons = true`，系统层 `programs.dconf.enable = true`。niri 不消费未绑定的 `MouseBack`/`MouseForward`，`BTN_SIDE`/`BTN_EXTRA` 直达应用
- **install.sh 生成配置后的即时验证**（`scripts/install.sh` / `install_en.sh`）：验证块从 `nix flake check` 改为单主机 `nix eval … system.build.toplevel.drvPath`，加 `timeout 120s`、`< /dev/null`、`--option accept-flake-config true`、`--no-write-lock-file`；stderr 直通终端（便于看出是在下载还是卡死），**超时（124/137）与失败分开提示**，两者都不阻断安装。全仓库体检降级为可选确认项并加 `--no-build`（避免在 Live ISO 上拉 niri/Hyprland 闭包）
- **foot 终端配置**（`home/common/foot.nix`）：HM `programs.foot.settings`，JetBrainsMono Nerd Font size=14、`pad=8x8`、beam 光标不闪烁、`colors-dark` 调色板由 `desktop.accentHex` 派生。注意光标颜色写在 `[colors-dark]` 的 `cursor` 键，`[cursor]` 段没有 `color` 选项

#### 重构
- **flake checks 拆分到 `lib/checks/`**（`default.nix` / `niri.nix` / `hyprland.nix`）：不再用硬编码参数副本，直接读 Home Manager 的真实输出（`xdg.configFile."niri/config.kdl"` / `"hypr/hyprland.lua"`），支持 `.text` / `.source` 与多用户；niri 走 `niri validate`，Hyprland 主路径 `Hyprland --verify-config`（0.47+ 自带 schema 解析），回退 `luac -p`（仅 Lua 语法，**带 WARN 且不失败**）。删除 `lib/niri-check-args.nix`，`flake.nix` 的 checks 输出缩为一行
- **`lib/checks` 非桌面主机防御**（`lib/checks/default.nix`）：改用 `nixosConfigurations.<host>.options.desktop.windowManager.isDefined` 探测（`isDefined` 不强制求值），未定义时 `lib.warn` 并跳过该主机的桌面配置校验。修掉「server 主机（不 import `modules/desktops/desktop.nix`）会让整个 `nix flake check` 失败」的潜伏问题
- **`desktop.windowManager` / `desktop.shell` 改为必填**（`modules/desktops/desktop.nix`）：取消默认值，改为 `assertions` 里用 `options.*.isDefined` 检查（**只读 options，不读 config**，否则未定义时会先抛原生错），漏写时输出中文可读报错并给出取值示例。install.sh / 模板 / demo / check-combos 均显式赋值，不受影响
- **Makefile 移除 `switch-home`**：本仓库不导出 `homeConfigurations`，`home-manager switch --flake .#user@host` 必错；「只更新用户环境」与 `switch` 是同一条命令，故删除该目标与 `USER` 变量，`HOST` 默认值由 `desktop`（仓库并无此主机）改为 `demo`

#### Bug 修复
- **initrd 挂根失败进 emergency**（`modules/hardware/disk-{qemu,sata,vmware-nvme}.nix`）：三个 disk 模块原先硬编码 `1=root / 2=/boot / 3=swap`，与 `setup-disk.sh` 实际创建的 `1=ESP(vfat) / 2=root(ext4)` **完全相反**。装完系统后在新克隆里 rebuild 时，占位版 `hardware-configuration.nix` 不含 `fileSystems`，这层 `mkDefault` 猜测值直接生效，导致 `/` 指向 ESP、`/boot` 指向根分区 → stage-1 挂载失败。现统一改为 `by-label`（`/dev/disk/by-label/nixos`、`/dev/disk/by-label/BOOT`，与 setup-disk 的 `mkfs` 卷标一致，且与 vda/sda/nvme 无关），并删除指向不存在分区的 `swapDevices`；`disk-auto.nix` 增加「`/` 的 fsType 不能是 vfat」断言，这类配置从此在 rebuild 期就会报错
- **Noctalia 配色写入路径修正**：4.7.6 的配置目录是 `$XDG_CONFIG_HOME/noctalia/`（不是 `quickshell/noctalia/`），`wallpaper-color.sh` / `wallpaper-watcher` 改为原子写 `colors.json`（16 个 MD3 `m*` 键），由 Noctalia 的 FileView + watchChanges 热重载
- **Hyprland 侧补齐会话启动项**：fcitx5 以 `-d` 自启、polkit agent 通过 `hl.on("hyprland.start")` 启动；niri 侧因忽略 XDG autostart，改用 `spawn-at-startup "fcitx5" "-d"`
- **setup-disk.sh 卡在「创建数据分区」**（`scripts/setup-disk.sh`）：`parted … mkpart primary "${EFI_SIZE_MIB}MiB}" 100%` 多了一个 `}`，展开成 `512MiB}` 让 parted 解析失败；配合 `set -euo pipefail`，脚本每次都停在「擦除已完成、ESP 已建好、数据分区未建」这个中间点，重跑必然重复同一失败，对外表现为「磁盘被清空后无法重新格式化」。英文版 `setup-disk_en.sh` 无此拼写错误，中英行为此前不一致
- **setup-disk 清理结果复检**（`scripts/setup-disk.sh` / `setup-disk_en.sh`）：清理后新增 `verify_disk_clean()`，校验目标盘「无挂载点、无活动 swap、`wipefs -n` 无残留签名」；不满足时打印 `fuser -vm` 的实际占用者并明确报错退出，不再带着残留继续走到 parted/mkfs 才报 `device or resource busy`（那时盘已被擦了一半）
- **新增 `-f, --force-reformat`**（`scripts/setup-disk.sh` / `setup-disk_en.sh`）：语义是「明确知道盘上有数据，直接清」——跳过清盘确认，并额外执行 `sgdisk --zap-all` 清掉备份 GPT 头（上次安装中断后 backup header 残留会让后续 `mklabel`/`mkpart` 失败）。与 `-y` 相互独立（`-y` 只管是否询问），且**不会跳过复检**

#### 文档
- **桌面选项必填化同步**（`architecture` / `faq` / `README` / `templates/host-template` / `hl4w-install/index*.html` 中英）：去掉「默认 hyprland / 默认 dms」表述，改为「必填（无默认值）」，示例值统一为 `niri` / `noctalia`；`hl4w-install` 的 `-W` / `-S` 参数表也一并把默认值改为 niri / noctalia
- **architecture 中英**：目录树与 checks 章节反映 `lib/checks/` 拆分、`Hyprland --verify-config` 主路径与 `luac` 回退的边界；disk 模块描述由 `/dev/vda1/vda2/vda3` 改为 by-label

### 2026-12-15

#### 功能改进
- **SDDM + sddm-astronaut 主题可配置化**（`modules/desktops/sddm.nix`）：从硬编码 `pkgs.sddm-astronaut` 改用 `pkgs.sddm-astronaut.override { embeddedTheme; themeConfig; }`（包原生 override 机制）。新增 7 个 `desktop.sddm.*` 可选项（主机 `configuration.nix` 覆盖）：`variant`（10 种变体：astronaut / cyberpunk / black_hole / purple_leaves / hyprland_kath 等）、`background`（默认跟随 `desktop.wallpaperPath`）、`fontSize`、`locale`、`dateFormat`、`blur`、`formBackground`
- **Catppuccin Mocha 主题统一**（`modules/desktops/unified-theme.nix` + `modules/desktops/theme-options.nix` + 各 WM/HM 模块）：系统级 accentHex 默认值从 `#3584e4`（Adwaita blue）改为 `#cba6f7`（Catppuccin Mauve），inactiveHex 从 `#3d3d3d` 改为 `#313244`（Catppuccin Surface0）。Hyprland/Niri/Kwgt 全部消费 theme-options 的 `desktop.accentHex`，不再各写一套颜色值
- **Niri 配置独立为 Home Manager 模块**（`home/common/niri-config.nix`）：从 Hyprland+Niri 混合的 `niri.nix` 拆出，KDL 配置（spawn-at-startup、键盘布局、workspace、窗口规则）独立管理

#### 重构
- **modules/system/default.nix 瘦身**（+215/-287 行）：剥离杂项选项，职责聚焦到 Nix 引擎配置、substituters/trusted-public-keys 三层下发（flake outputs → specialArgs → system default.nix → options）
- **home/common/cli.nix 清理**：+88/-98 行，按 tool 分组，每个 tool 写用途说明和选它的理由
- **hosts/demo/configuration.nix 与 home/hosts/demo.nix 同步**：shell=noctalia、windowManager=niri、inputMethodEngine=pinyin、wallpaperColor.enable=false

#### 探索性尝试（已回滚）
- Shell-native greeter（noctalia-greeter / dms-greeter 替代 SDDM）在 VMware 上因 wlroots DRM seat 链权限问题（`/dev/tty0` VT 切换、seatd socket、logind session owner）未能打通。回滚到 SDDM，待后续在物理机上验证后再迭代
- Shell-owns-wallpaper（Noctalia/DMS Shell 内建壁纸渲染替代 hyprpaper）与 Shell greeter 探索一起回滚

#### 移除
- **LAN 二进制缓存 10.3.2.91:5000**（`flake.nix` + 4 个脚本的 `ensure_nix_conf_cache()`）：nix-serve 无法产出 `.narinfo.sig` 签名，trusted-substituters 绕过方案引入额外复杂度。需要自定义镜像时在 `flake.nix` `nixConfig.substituters` 最前面加一行即可

### 2026-12-14

#### 功能改进
- **install_en.sh 补齐 214 行，与 install.sh 功能完全同步**（`scripts/install_en.sh`）：之前英文版落后中文版整整 6 个功能模块——`-Q/--password` CLI + `INITIAL_PASSWORD` 变量、`HOST_EXISTS` / `PREBUILT_HOST` 检测、`detect_preset_password()` 预置密码读取、交互式密码双次确认、`patch_desktop_options()` 预置主机 desktop patch（支持 dot-access 和 block 两种 Nix 写法）、configuration.nix 里 password 字段写入（新主机写 `"escaped"`，更新主机写 `null`）。骨架 diff 中文版 521 行 / 英文版 404 行 → 补完后功能完全一致，仅注释语言不同
- **setup-disk_en.sh 分区表刷新逻辑与中文版对齐**（`scripts/setup-disk_en.sh`）：英文版之前缺少 `partx -d "$DISK"` 整体清空步骤；sysfs 接口从整盘 bitmap（`echo "-pnum" > partition`）统一为单分区节点（`echo 0 > "$p/partition"`），中文版的 `{ ...; } 2>/dev/null || true` group command 写法同步过去，sysfs Permission denied 错误在 QEMU live ISO 上静默吞掉
- **统一入口速查表（FAQ 文档）**（`docs/faq.md` / `_en.md`）：把分散的"如何添加包？"和"如何启用 Docker？"两个章节合并为一张 16 行的"添加 / 修改功能入口速查表"——用户按"我想做什么"反推"改哪个文件、写什么 Nix 选项"，覆盖 4 种包层级（system / user CLI / desktop GUI / dev LSP）+ 12 种功能开关（Docker / Libvirt / WM 切换 / Shell 切换 / 字体 / 输入法 / NVIDIA / 蓝牙 / WiFi / 打印机）。每个条目写清楚**不能改什么**（如 "NOT virtualisation.nix"）避免踩 mkDefault 的坑
- **Docker 启用说明独立成文**（`docs/faq.md`）：原来分散在 CHANGELOG、configuration.nix 注释、virtualisation.nix 注释的 Docker 说明，统一到 FAQ。明确"不要改 virtualisation.nix（那里 mkDefault false 就是让主机覆盖用的）、改 hosts/<host>/configuration.nix 两行、Demo 已显式写 `= false` 改 true 即可"
- **README 快捷安装段补 `lsblk` 磁盘识别**（`README.md` / `README_en.md`）：setup-disk.sh 会清空目标盘——先 `lsblk -o NAME,SIZE,MODEL,TYPE` 看一眼再确认。示例输出里区分了 QEMU HARDDISK（选它）和 USB Flash Drive（别选，可能是安装介质）
- **所有非 CHANGELOG 文档去掉 "NixOS 26.05" 版本号**（12 个 .md 文件 +30/-30 行）：CHANGELOG 保留历史记录，但 architecture / faq / migration / glossary / hardware-compatibility 等 prose 里统一写 `NixOS`、`Home Manager`、`nixpkgs`。git 分支名 `nixos-26.05` / `release-26.05` 和 ISO 文件名 `nixos-minimal-26.05.iso` 保留不动
- **architecture.md 同步仓库实际状态**（`docs/architecture.md` / `_en.md`）：目录树补 hardware-configuration.nix、theme-options.nix、theme-niri.nix、demo.md / demo_en.md；Flake 配置从小标题 Global Configuration (nixConfig) 扩展到 (nixConfig + outputs)，补 LAN 本地缓存 http://10.3.2.91:5000（之前完全没提）、完整 trusted-public-keys 列表、双份定义原因（trusted-public-keys 是 restricted setting，flake 的 nixConfig 下发被 Nix 忽略）；模块表补 theme-options.nix（desktop.theme/accentHex/inactiveHex）和 theme-niri.nix（KDL 追加 + deep-merge 原理）

#### Bug 修复
- **所有 shell 脚本强制 LF 行尾**（`.gitattributes` + 14 个 .sh 文件自动 fix）：Windows autocrlf=true 让 working tree 里全是 CRLF，Linux 上执行直接 `bad interpreter: bash^M`。`.gitattributes` 加 `*.sh eol=lf` / `*.nix eol=lf`，任何平台 clone 都不会再生成 CRLF
- **setup-disk.sh / setup-disk_en.sh QEMU live ISO sysfs Permission denied**（line ~340）：Bash 重定向陷阱——`[ -w ] && echo 0 > file 2>/dev/null || true` 里重定向在主 shell 层面，`2>/dev/null` 捕获不到内核拒绝的 Permission denied。改为 `{ [ -w ... ] && echo 0 > file; } 2>/dev/null || true` group command 把整个 stderr 吞掉

### 2026-12-13

#### Bug 修复
- **脚本默认值从 hyprland/dms 对齐到 demo 仓库预置的 niri/noctalia**（`scripts/install.sh` / `install_en.sh` / `setup-disk.sh` / `setup-disk_en.sh`）：4 处改动——install.sh PREBUILT_HOST 兜底默认值、setup-disk.sh prompt_choice 选项顺序（niri 排第 1）、所有 case 菜单 Enter 默认提示、help 示例。用户显式选 hyprland/dms 仍可

#### 文档
- **demo 快速安装文档全部更新为中文**（`docs/demo.md`）：原来只有 demo_en.md 英文版，补齐中文版 Hypervisor 安装指南（QEMU / VMware SATA+NVMe / VirtualBox）和"安装脚本行为矩阵"（setup-disk.sh / install.sh × 预置主机 × 新主机 × patch 场景的 8 行覆盖表）

#### 代码质量
- **所有 shell 脚本 bash -n 语法检查通过**：14 个脚本全部 exit 0

### 2026-12-12

#### 功能改进
- **setup-disk.sh 自动跳过预置主机的交互提示**（`scripts/setup-disk.sh`）：HOST_TYPE / WM / SHELL / POLKIT 四组提示从仓库克隆**之前**移到克隆**之后**，新增 `SKIP_PRESET_HOST_PROMPTS` 检测——当 hosts/$HOSTNAME 存在且没 `-f` 时，4 组提示全部跳过，有明确 info 提示 "Skipping host-type/wm/shell prompts for prebuilt host"
- **install.sh 交互模式跳过 HOST_TYPE / WM / SHELL / POLKIT 提示**（`scripts/install.sh`）：PREBUILT_HOST 时不弹任何 case 菜单，自动继承仓库里的配置文件；用户显式传 `-T/-W/-S/-P` 则按用户意图覆盖（触发后面的 patch_desktop_options）
- **install.sh 预置主机 patch 而非重写 desktop 选项**（`scripts/install.sh`）：新增 `patch_desktop_options()` 函数，SKIP_CONFIG_GEN=true（配置不重写）且用户显式传了 `-W/-S/-P` 时，只 sed 替换 configuration.nix 里的 `desktop.windowManager = "..."` / `desktop.shell = "..."`，其余 demo 预置的精简配置（enableInputMethod=false、docker=false 等）全部保留。支持两种 Nix 写法（dot-access 和 block）
- **install.sh / setup-disk.sh 自动检测预置密码**（`scripts/install.sh` / `install_en.sh` / `setup-disk.sh` / `setup-disk_en.sh`）：detect_preset_password() 函数从 hosts/$HOSTNAME/configuration.nix 里 grep `password = "xxx"`（非 null、非空），自动复用，跳过两次交互密码输入。优先级：环境变量 INITIAL_PASSWORD > 预置密码 > 交互提示。demo 主机写了 `password = "demo"`——跳过后全程零密码输入

#### 文档
- **demo.md 补"安装脚本行为矩阵"**（`docs/demo.md` / `demo_en.md`）：setup-disk.sh / install.sh × 预置主机 vs 新主机 × patch vs 重写 × 跳过 vs 交互——8 行完整覆盖表

### 2026-12-11

#### 功能改进
- **LAN 本地二进制缓存（10.3.2.91:5000）作为 substituters 第 1 项**（`flake.nix`）：内网机器构建秒级命中。trusted-public-keys 新增 lan-cache 签名 key。nixConfig 和 outputs 两个位置同步更新

### 2026-12-10

#### 功能改进
- **4 种组合桌面 Shell 自动启动统一方案**（`home/common/hyprland.nix` / `home/common/niri.nix`）：Hyprland 用 Lua callback `hl.on("hyprland.start")` → `hl.exec_cmd(shellBin)`，Niri 用 KDL 顶层节点 `spawn-at-startup "shellBin"`。各自用官方推荐且无已知 bug 的路径（Hyprland `exec-once` 有进程杀不死的 known issue），不再依赖 `shell-noctalia-autostart.nix` XDG autostart（Hyprland 从 SDDM fork 时 `xdg-desktop-autostart.target` 永远不激活，`.desktop` 文件是死条目；DMS 同理，`wantedBy=graphical-session.target` 永远不触发）
- **新增 `desktop-options.nix` 纯 option 定义**（`modules/desktops/desktop-options.nix`）：`windowManager` / `shell` 两个 enum option，只用于 `flake.nix` → `home-manager.sharedModules` 注入 HM 模块系统，这样 HM 模块（hyprland.nix / niri.nix）可读 `config.desktop.*`。NixOS 模块链里 `desktop.nix` 内联注册同名 options.desktop（两个独立模块系统，不会跨系统 merge；enum 的 simpleMerge = `if conf == null then def else conf`，不递归不传 head()，零崩溃风险）
- **demo 默认组合改为 Niri + Noctalia**（`hosts/demo/configuration.nix` / `home/hosts/demo.nix`）：原来继承 desktop.nix 默认 `windowManager="hyprland"`, `shell="dms"`；现在显式覆盖为 `niri` + `noctalia`，HM imports 从 hyprland.nix + theme-hyprland.nix 换成 niri.nix
- **`shell-noctalia-autostart.nix` 不再被任何 host import**（`home/common/shell-noctalia-autostart.nix` 文件仍保留在仓库等 VM 验证，下次 commit 清理），`install.sh` / `install_en.sh` 也移除了 Noctalia case block

#### 代码质量
- **临时 COMMIT_MSG.txt 写入流程改用 git reset + rm**：之前两次不小心把 COMMIT_MSG.txt commit 进仓库（第一次 amend force push 被策略拦了），现在先 `git reset HEAD COMMIT_MSG.txt` 取消暂存、commit 真正的改动、最后删 COMMIT_MSG.txt

#### 文档
- **architecture.md / architecture_en.md 升至 v0.1.1**：目录树补 desktop-options.nix，demo 描述更新为 Niri + Noctalia，hyprland.nix/niri.nix 模块说明加 shell 启动机制，flake.nix 代码块 sharedModules 加 desktop-options.nix 注释
- **shortcuts.md / shortcuts_en.md 升至 v0.1.1**

#### Bug 修复
- **Hyprland/Niri HM 模块读不到 `config.desktop.shell`**：HM 的 `config` 是 HM 自己的 options 树（`config.wayland.windowManager.hyprland.*`），NixOS 层的 `desktop.shell` 不在里面。修法：desktop-options.nix 注册到 HM sharedModules，HM 模块系统有了自己的 `config.desktop.shell` enum option（默认 "dms"）；真正的 NixOS 层值（host 里 override 为 "noctalia"）通过 HM 模块系统的 config 树传递。两层各自独立的 enum simpleMerge，零崩溃

#### 探索总结（已解决的踩坑）
| 错误 | 根因 | 解决 |
|---|---|---|
| `expected a list but found a string: "#3584e4"` | `lib.types.attrs` merge 对子 key 递归调 `filterAttrsByKey` → 字符串传 `head()` | 删除 `lib.types.attrs` option — 不定义 attrset option |
| `cannot coerce partially applied primop substring to a string` | `builtins.substring` 是 3 参数 primop，只传 2 个时 Nix 返回部分应用函数 | 用 `builtins.substring 1 6 hex`（完整 3 参数）|
| `expected a list but found a string: "#3584e4"`（第二次）| `builtins.tail` 给 list 用，string 不是 list | 改回 `builtins.substring 1 6 hex` |
| `attribute 'windowManager' missing` | 删除 sharedModules 后 HM 模块系统里没有 `config.desktop.*` | desktop-options.nix 注册到 sharedModules（enum 类型，不会崩）|

### 2026-12-08

#### Bug 修复
- **SDDM 主题无法加载**（`modules/desktops/sddm.nix`）：原 `theme = "breeze"` 错误 —— `pkgs.kdePackages.breeze` 是 Plasma 视觉风格包（装到 `share/plasma/plasmastyles/`），不是 SDDM 主题。SDDM 主题必须位于 `share/sddm/themes/<name>/`。修复：切换到 `pkgs.sddm-astronaut`（现代极简风格，路径 `themes/sddm-astronaut-theme/`，theme 选项同步改为 `"sddm-astronaut-theme"`），并通过 `extraPackages` 注入 `qtmultimedia` / `qtsvg` / `qtvirtualkeyboard` 解决 greeter QML 模块缺失
- **Niri KDL 整体解析失败**（`home/common/niri.nix`）：连续三次 parse error 逐层定位：① `workspace-strip {}` —— Niri 根本没有内置 workspace strip（那是 waybar/ags 的事）；② `border {}` / `font {}` 作为顶层节点 —— Niri 里 `border` 和 `focus-ring` 都是 `layout {}` 的子块，`font {}` 整个不存在（字体靠 GTK/Qt 环境变量）；③ `switch-preset-column-width` 参数 `"10%"` 应为 `"+10%"` / `"-10%"`，以及 `focus-workspace-by-index` / `move-column-to-workspace-by-index` 名错（Niri 用裸 `focus-workspace` / `move-column-to-workspace`，参数是位置裸数字不是带引号属性）

#### 功能改进
- **Niri 快捷键重写并与 Hyprland 物理键对齐**：从 9 条增至 22 条，补齐 workspace scroll、preset column widths、maximize column、consume/expel、column-to-workspace-up/down；dispatcher 名全部对照 Niri 官方 default-config.kdl 和 Rust Action enum
- **Hyprland + Niri 同时支持 Noctalia shell**：新增 `home/common/shell-noctalia-autostart.nix`（XDG autostart `.desktop`），Niri/Hyprland 原生支持，一个模块覆盖两个 WM
- **Rofi 快捷键从 Super+R 改为 Super+Space**（Hyprland 和 Niri 同步），Mod+R 在 Niri 空出来后归位 `switch-preset-column-width`

#### 默认值变更（opt-in）
- **Docker 默认关闭**：`modules/services/virtualisation.nix` 的 `docker.enable` 从 `mkDefault true` 改为 `mkDefault false`；`install.sh` / `install_en.sh` / `host-template` 的 `extraGroups` 移除 `"docker"`；需要时显式 `virtualisation.docker.enable = true` + 用户组加回 `"docker"`
- **setup-disk.sh 加密改为 opt-in**：原默认开启 LUKS2，改为默认关闭，交互提示 "是否启用磁盘加密?"（y/N），新 flag `-e / --crypto`

#### 代码质量
- **统一确认提示格式**：全部 8 个脚本（install/setup-disk/setup-direnv/clean 的中英文版）`confirm()` 函数提示从 `(y/N)` 统一改为全小写 `(y/n)`

## [v0.1.0] - 2026-12-01
> 首个社区版本。第一阶段重构完成：主机自动发现、install.sh 不再修改已跟踪文件、预置 demo 主机、模块层级精简。

### 2026-12-03
- **demo 主机 hypervisor 自动探测磁盘布局**（`modules/hardware/disk-auto.nix` + `hosts/demo/configuration.nix`）：fileSystems 从 hardware-configuration.nix 抽离，拆成 `disk-qemu.nix`（/dev/vda*）/ `disk-sata.nix`（/dev/sda*，VirtualBox 也复用）/ `disk-vmware-nvme.nix`（/dev/nvme0n1p*）三个独立模块；disk-auto.nix 在 **Nix 求值期** 用 `builtins.readFile` 读 DMI (`/sys/class/dmi/id/*`) + `builtins.pathExists` 查 `/dev/{vda,sda,nvme0n1}` 自动选对模块，优先级 DMI > 设备路径 > fallback disk-qemu.nix。真实机器用 nixos-generate-config 生成 hardware-configuration.nix 后自动覆盖（后声明的模块覆盖前面的）
- **VirtualBox hypervisor 支持**：disk-auto.nix 新增 DMI 关键字 "VirtualBox"/"Oracle"/"innotek"，复用 disk-sata.nix（VirtualBox 默认 SATA → /dev/sda*）；hardware-configuration.nix 补 vboxvideo/vboxguest/vboxsf 内核模块；modules/services/virtualisation.nix 加 `virtualisation.virtualbox.guest.enable = mkDefault true`（Guest Additions，提供时间同步/剪贴板/分辨率自适应）
- **为什么不能 mkDefault 自动探测 fileSystems？** NixOS fileSystems 是纯求值期静态的（不像 qemu-guest-agent 那样可以运行时 systemd 服务自动判断 hypervisor），disk-auto.nix 等价于"运行前最后一刻"做决定
- **替换 nemo + nemo-extensions 为 nemo-with-extensions 聚合包**（`home/common/apps.nix`）：nixpkgs 顶层无单独 `nemo-extensions` 属性，`nemo-with-extensions` 自动拉入 nemo 本体 + fileroller/gtkhash/media-columns/renamer 等常用扩展
- **新增 keepassxc / vscodium**（`home/common/apps.nix`）：密码管理器 + VSCodium 编辑器（开源版 VS Code）
- **文档全量核验 + demo 适配场景说明**（`README.md` / `README_en.md` / `docs/architecture.md` / `_en.md`）：快速体验段新增 hypervisor 支持表（VMware SATA/NVMe、VirtualBox、QEMU/KVM、Proxmox）和不适用场景（Hyper-V/Xen/bhyve、物理机、LVM/LUKS、ARM），architecture 目录树补 disk-*.nix 说明，outputs 段解释"为什么 fileSystems 不能 mkDefault"

### Added
- **预置 demo 主机**（`hosts/demo/configuration.nix` + `home/hosts/demo.nix`）: 全新 clone 后不跑 install.sh 也能直接 `nix flake check` / `nix build .#nixosConfigurations.demo`。QEMU/VMware 通用硬件（vmwgfx + virtio + modesetting），Hyprland + SDDM + Fcitx5 + WowType + Catppuccin + 最小应用集（foot / rofi / nemo-with-extensions / evince / loupe / firefox / keepassxc / vscodium）。用户名 `demo`，由 `home-manager.users.demo = import ../../home/hosts/demo.nix` 在主机配置里声明
- **QEMU Guest Agent 模块**（`modules/hardware/qemu-guest-agent.nix`）: 与已有的 VMware open-vm-tools 并列，都用 `lib.mkDefault true`，hypervisor 自动探测启用
- **主机自动发现**（`flake.nix`）: `nixosConfigurations` 由 `builtins.readDir ./hosts` 枚举所有子目录（排除 `common/`），`lib.foldl'` 生成 attrset。新建 `hosts/<host>/configuration.nix` 后自动出现在 `nixosConfigurations` 里，**无需再修改 flake.nix**
- **install.sh 主机名校验**（`scripts/install.sh` / `install_en.sh`）: HOSTNAME 确定后立即校验 `^[a-z0-9-]+$`，非法值（如 `Bad_Host`）立即报错退出并给出明确提示
- **secrets README 更新**（`secrets/README.md`）: 明确首发不带 secrets、当前仓库无加密文件、所有模块在无 secrets 时能正常求值。补充 agenix 和 sops-nix 两套接入方案的完整步骤（flake input + NixOS 模块 + 加密消费），`.gitignore` 已排除 `secrets/*.age` 和 `secrets/*.key`
- **硬件兼容性表**（`docs/hardware-compatibility.md` / `_en.md`）: 基于仓库实际存在的硬件模块生成，覆盖 GPU（Intel核显 / AMD核显独显 / NVIDIA RTX 30/40 系列 / VMware / QEMU / modesetting）、音频、网络、蓝牙、存储、虚拟机 Guest Agent、固件七大类。每条标注"已验证" / "理论支持" / "暂不支持" 状态，并列出对应模块路径和已知限制。README 文档索引已同步
### Changed
- **用户名声明下沉到每台主机**（`hosts/common/default.nix` + `hosts/*/configuration.nix` + `flake.nix`）: 删掉 `flake.nix` 里写死的 `USERNAME = "youruser"` 占位符，删掉 `hosts/common/default.nix` 里写死的 `users.users.youruser` 块，删掉 `mkHost` 里写死的 `home-manager.users.${USERNAME}`。每台主机的 `configuration.nix` 自己声明 `users.users.<name>` + `home-manager.users.<name> = import ../../home/hosts/<name>.nix`。安装脚本不再 sed 任何已跟踪文件
- **install.sh 彻底重写**（`scripts/install.sh` / `install_en.sh`）: 所有 `sed` 命令（flake.nix USERNAME、home/common/git.nix userName/email、遍历 targets 目录替换 youruser）全部删除。删掉对 flake.nix 的 `awk` 操作（自动发现后无需插入主机行）。删掉 `nix flake lock` 步骤（flake.lock 入库后用户无需刷新）。硬件配置生成失败从 `error exit 1` 降为 `warn`（每台机器硬件私有，用户自行决定是否入库）。git add 只 add `hosts/$HOSTNAME` + `home/hosts/$HOSTNAME.nix` + 可选的 `hardware-configuration.nix`
- **`home/common/git.nix` 占位符 `mkDefault` 化**（`home/common/git.nix`）: `userName = "Your Name"` / `userEmail = "your.email@example.com"` / `signing.key = "your-gpg-key-id"` / `signByDefault = true` 全部改为 `lib.mkDefault`。install.sh 在生成 `home/hosts/$HOSTNAME.nix` 时追加 `programs.git.settings.user.name/email = lib.mkForce ...` 覆盖默认值——不再 sed home/common/git.nix
- **NVIDIA 驱动默认关闭**（`modules/hardware/nvidia.nix`）: `enable = lib.mkDefault false`，硬件探测后按需启用。支持 open-kernel-module（RTX 40+）和 proprietary 两种路径
- **通用显卡驱动**（`hosts/common/hardware-common.nix`）: 新增 `services.xserver.videoDrivers = lib.mkDefault [ "vmwgfx" "virtio" "modesetting" ]`，覆盖 VMware / QEMU / 物理机 fallback。硬件探测后由主机级模块覆盖
- **`.gitignore` 清掉 `flake.lock` 忽略**：锁文件入库，让 `nix flake check` 能直接验证版本一致性
- **版本号升级**（`flake.nix` description 注释 `v0.0.6` → `v0.1.0`）
### Removed
- **整个 sed 修改已跟踪文件的方案**：flake.nix、home/common/git.nix、hosts/common/default.nix、modules/services/virtualisation.nix 不再被 install.sh 修改
- **`modules/input-method/default.nix` 的 `fcitx5-rime` addon**（上一轮 wowtype 集成已删，这次确认无残留）
- **三台主机 `configuration.nix` 里的 `imports = [ ./hardware-configuration.nix ]`**（仓库里没有这个文件，硬件能力由 hardware-common.nix + 主机级模块提供；真实机器硬件配置由 install.sh 本地生成，不入库）
- **`nix flake lock` 作为安装步骤**：flake.lock 入库后，新 clone 用户首次构建不需要刷新

### 2026-12-04（demo 精简版 + 脚本硬化 + 磁盘模块归一化）

#### Added
- **`home/common/lite.nix`**（demo 精简版 home 配置）：只 import shell.nix、fastfetch.nix、rofi.nix、cli.nix、git.nix；跳过 dev-lsp、editor、pywal、wallpaper-watcher、input-method（约 200MB）。替代原 `home/common-lite.nix` 路径
- **`modules/hardware/disk-auto.nix`** 重写 hypervisor 自动探测：DMI 关键字 + `/dev` 设备路径双重探测，fallback 到 `disk-qemu.nix`；返回 `{ imports = [ diskPath ]; }` attrset 而非裸 import
- **`modules/hardware/disk-sata.nix`**（`disk-vmware-sata.nix` 重命名）：VMware 和 VirtualBox 共用 SATA 磁盘模板
- **`modules/hardware/disk-qemu.nix` / `disk-sata.nix` / `disk-vmware-nvme.nix`**：全部包 `lib.mkDefault true`，让 hardware-configuration.nix 永远优先覆盖
- **setup-disk.sh 硬化**：交互强制密码提示（两次确认 + 非 TTY 报错），通过 `INITIAL_PASSWORD` 环境变量透传给 install.sh；所有清理命令加 `timeout` 防卡死；擦除序列：swapoff → umount -R → vgchange -an → cryptsetup luksClose → wipefs -a → dd 1MiB GPT 头 → parted 创建分区 → partprobe → partx -d 暴力刷新内核分区表；EFI 分区大小按磁盘容量自动缩放（10GiB+: 512MiB, 2-10GiB: 256MiB, 512MiB-2GiB: 128MiB, <512MiB: 32MiB）
- **install.sh 新增 `-Q/--password` 和 `-f/--force`**：新建主机时密码强制（while 循环），更新已有主机时可留空；默认保留已有主机配置（SKIP_CONFIG_GEN=true），需显式 `-f` 才覆盖；`_escape_nix_string` 转义密码

#### Changed
- **demo/configuration.nix 精简**：新增 `desktop.enableInputMethod = false`（砍 WowType+fcitx5+Catppuccin ~200MB），新增 `virtualisation.docker.enable = false`（砍 Docker ~200MB），`extraGroups` 去掉 docker 组，加初始 `password = "demo"`；import 路径改为 `../../modules/hardware/disk-auto.nix`
- **home/hosts/demo.nix**：import `../common/lite.nix`（不是 `../common/default.nix`），home.packages 只有 foot + rofi + nemo
- **modules/desktops/desktop.nix**：`desktop.enableInputMethod` 改为 `lib.mkOption`（bool，default=true），input-method/default.nix 用 `lib.mkIf config.desktop.enableInputMethod` 跳过整个输入法模块
- **modules/services/virtualisation.nix**：`virtualisation.virtualbox.guest.enable = lib.mkDefault true`（VirtualBox Guest Additions）；`virtualisation.docker.enable` 加 `lib.mkDefault`
- **所有 guest 工具包 `lib.mkDefault true`**：qemu-guest-agent.nix 和 virtualisation.nix 里的所有 hypervisor guest 工具都用 `lib.mkDefault true`（非对应 hypervisor 无副作用）
- **home/apps.nix**：`nemo` → `nemo-with-extensions`（聚合包）

#### Fixed
- **disk-auto.nix Bug**：所有裸 `any` → `lib.any`，所有裸 `_` → lambda `needle:`；返回 attrset `{ imports = [ diskPath ]; }` 而不是裸 `import diskPath`
- **所有 .nix 文件清除 UTF-8 BOM**
- **全量 md 文档同步**：glossary 版本号更新 v0.0.6 → v0.1.0、demo 精简版说明、disk-sata.nix 命名统一、脚本参数（-f/-Q、setup-disk.sh 交互密码）补充

### 2026-12-02（社区版首次构建验证）
> silas 在 NixOS 实体机上跑完 install.sh + nix flake check，暴露了 5 个 option 路径 bug 和 flake.nix 作用域问题。全部修复，demo 主机构建通过，flake.lock 入库。

#### Added
- **`flake.lock` 入库**（commit `ed87ea0`）：锁定 nixpkgs `nixos-26.05`（`9aa1957`）、home-manager `release-26.05`（`8427ce8`）、wowtype `release`。新 clone 用户 `nix flake check` / `nix build` 零刷新

#### Fixed
- **`services.qemuGuest` 路径**（`modules/hardware/qemu-guest-agent.nix`）：原 `services.qemu-guest-agent.enable`（连字符）在 NixOS 26.05 中**不存在**，正确路径是驼峰 `services.qemuGuest.enable`。NixOS 模块文件名叫 `qemu-guest-agent.nix` 但注册的 option path 是驼峰——从文件名臆测路径导致
- **flake.nix checks 输出作用域**（`flake.nix`）：原 `checks = ... nixosConfigurations.${name} ...` 在 `in { ... }` 块内引用同层 attrset `nixosConfigurations`，Nix attrset 成员**并行求值**互相不可见。修复：把 foldl' 结果提到 let 绑定 `nixosConfs`，`nixosConfigurations` 和 `checks` 都引用 let 变量
- **`demo.nix` 缺 `lib` 形参**（`home/hosts/demo.nix`）：函数签名 `{ pkgs, config, ... }:` 里没有 `lib`，但 L15-16 用了 `lib.mkForce "Demo User"` / `lib.mkForce "demo@example.com"` 覆盖 git 默认值 → `undefined variable 'lib'`
- **install.sh 缺 fi**（`scripts/install.sh` L630-659）：4 层嵌套 if-else-fi 里 `command -v nixos-generate-config` 的 if 块缺少 fi，bash 解析时 L653 的 `else` 找不到匹配的 if → `unexpected token 'else'` 语法错误。install_en.sh 已正确
- **install.sh 生成的 configuration.nix 缺 `./hardware-configuration.nix` import**（两个脚本）：硬件配置会生成（`nixos-generate-config`）但 imports 里只留了注释"由用户自行生成后加入"，真实主机构建时报 `fileSystems 未声明根文件系统`。修复：无条件写入 `./hardware-configuration.nix` + 详细注释
- **`trusted-public-keys` restricted setting**（`flake.nix`）：`nixConfig.trusted-public-keys` 对普通用户是 restricted setting，Nix 会输出 `Ignoring the client-specified setting` 警告（不是错误，但每次跑都烦）。公钥仍通过 outputs let 里的 `trusted-public-keys` → `specialArgs.nixTrustedPublicKeys` → `modules/system/default.nix` 的 `nix.settings.trusted-public-keys` 下发（系统层非 restricted）

#### Reverted
- **`programs.zsh.oh-my-zsh` → `ohMyZsh` 改反了**（`home/common/shell.nix`）：错误分析以为连字符在 attrpath 里非法，但 Nix 会**自动把连字符 attrpath segment 解析为字符串键**（`a.b-c.d` ≡ `a."b-c".d`）。HM 26.05 官方 option 路径确实是 `programs.zsh.oh-my-zsh`（见 HM manual 选项页和 `modules/programs/zsh/plugins/oh-my-zsh.nix`）。silas 构建时 Nix 提示 `ohMyZsh` 不存在、建议 `oh-my-zsh`——立即回滚并确认规则

#### Changed
- **install.sh / 模板 imports 首行**：install.sh（两个脚本）和 `templates/host-template/configuration.nix` 现在都无条件写入 `./hardware-configuration.nix` 作为第二 import（在 `../common/default.nix` 之后），含详细注释说明 fileSystems/swap/UUID 是每台机器独有的硬件信息
- **demo 主机加注释说明故意不带 hardware-configuration.nix**：它是 VM 通用配置，`nix flake check` 只做语法+选项校验不检查 hardware assertions；真实主机（install.sh 生成）强制 import

## [v0.0.6] - 2026-11-26
### Added
- **集成 WowType 智能拼音输入法**（`flake.nix` + `modules/input-method/default.nix`）: 新增 flake input `wowtype = github:Gloridust/WowType/release`（`inputs.nixpkgs.follows = "nixpkgs"`，保证与系统共用同一份 fcitx5，避免 addon 与框架版本不匹配）。在 `i18n.inputMethod.fcitx5.addons` 中安装为 fcitx5 引擎，并加入 `environment.systemPackages` 以提供 `wowtype-config` / `wowtype-check` / `wowtype-show` 命令。WowType 提供整句输入、半成品词、容错纠错、简拼、中英混打、离线语音、emoji、互译、双拼等功能，词库（89 万词）随包提供、默认全本地运行。**首次启用需执行一次 `wowtype-config --add-to-group`**（写入 `~/.config/fcitx5/profile`，该文件是运行时状态、不由本仓库声明式管理），随后 `fcitx5 -r` 或重新登录生效；也可在 Fcitx 5 配置工具中手动添加
- **Rofi 背景自动取当前壁纸**（`home/common/pywal.nix` + `home/common/rofi.nix` + `home/common/rofi/config.rasi` + 4 个壁纸脚本）: `config.rasi` 通过 `@import "~/.cache/current_wallpaper.rasi"` 取 `@current-image`，mainbox 用 `background-image: @current-image` 铺当前壁纸。变量文件由三处生成：(1) `pywal.service` 登录取色后（整个流程重构为 `writeShellScript`，替代原先的 ExecStart 长串拼接）；(2) `wallpaper-watcher` 检测到壁纸变更并取色后；(3) 手动 `wp-color` 后。rasi 内容为 `* { current-image: url("/path", height); }`（与 gitea-nixfiles25 的 `wallpaper.sh` 一致，本地绝对路径 + 按高度缩放）。`rofi.nix` 增加 activation 兜底：文件不存在时写 `* { current-image: none; }`，避免 `@import` 目标缺失导致 rofi 报 `Failed to import`
- **Rofi 启动器配置**（`home/common/rofi.nix` + `home/common/rofi/config.rasi`）: 此前仓库只装了 `pkgs.rofi`，没有任何主题配置。参考 gitea-nixfiles25 的 `home/rofi/config.rasi` 移植：Catppuccin Mocha 配色、900px 宽、10px 圆角、2px 强调色边框、横向双栏（左侧输入框与模式切换、右侧 8 行列表）、hover 选中、`drun` + `run` 双模组、Papirus-Dark 图标。相对原配置做了三处优化：(1) 原实现用 `home.activation` 里的 `cp -rf configs/* ~/.config/rofi/` 命令式拷贝，改为 `xdg.configFile` 声明式安装；(2) 去掉对 `~/.config/settings/rofi-font.rasi`、`rofi-border.rasi`、`~/.cache/current_wallpaper.rasi`、`~/.cache/wal/colors-rofi-pywal` 的 `@import`（目标缺失时 rofi 会报 Failed to import / 颜色变量未定义），字体、边框、配色全部内联；(3) 字体由未安装的 Fira Sans 换成仓库已装的 JetBrainsMono Nerd Font，并修正原文件的编码乱码
- **`powermenu` 电源菜单脚本**（`home/common/rofi.nix`）: 用 `writeShellScriptBin` 生成，`rofi -dmenu` 提供「注销 / 重启 / 关机」，分别执行 `loginctl terminate-user`、`systemctl reboot`、`systemctl poweroff`
- **fastfetch 自定义配置**（`home/common/fastfetch.nix`，新增模块）: 通过 `xdg.configFile."fastfetch/config.jsonc"` 生成 JSONC 配置（fastfetch 原生格式，支持注释）。内容：NixOS 内置 logo、` ➜ ` 键值分隔符，模块顺序为 title / os / host / kernel / uptime / packages → wm / de / shell / terminal → cpu / gpu / memory / swap / disk(`/`) → localip / locale / datetime / colors，按 `break` 分组排版。已在 `home/common/default.nix` 的 imports 中加入
- **zsh 首次打开终端时展示 fastfetch**（`home/common/shell.nix`）: 在 `programs.zsh.initContent` 中新增 fastfetch 调用。用 `$XDG_RUNTIME_DIR/.fastfetch-shown-$(id -u)` 标记文件控制显示时机——该目录由 logind 按登录会话创建、注销时清理，因此每次登录只有**第一个**终端窗口会打印系统信息，后续新开窗口与嵌套子 shell 均不重复。`fastfetch` 包本身早已在 `home/common/cli.nix` 中，此处仅补显示逻辑；命令不存在时静默跳过

### Changed
- **安装脚本克隆配置仓库改用浅克隆**（`scripts/setup-disk.sh` / `setup-disk_en.sh`）: `git clone "$REPO_URL" .` 改为 `git clone --depth 1 "$REPO_URL" .`。安装阶段只需要最新一份文件，不需要 git 历史（`install.sh` 不读取提交历史，Nix flake 只要求文件已 tracked），浅克隆可显著减少国内网络下的下载耗时与磁盘占用；后续 `git pull --ff-only` 在浅克隆上仍可正常拉取更新；同步更新了 README、`docs/`、安装页 `hl4w-install/*.html` 与 `wallpapers/README.md` 中展示的 clone 命令，统一加上 `--depth 1`
- **Rofi 壁纸背景改用模糊版**（`home/common/pywal.nix` + 4 个壁纸脚本 + `home/common/cli.nix`）: 参考 gitea-nixfiles25 的 `home/hypr/scripts/wallpaper.sh`，取色后额外生成 `~/.cache/blurred_wallpaper.png`（`magick` 先 `-resize 75%` 再 `-blur 50x30`），rasi 的 `@current-image` 指向该模糊图，避免壁纸细节干扰列表文字；`magick` 缺失或处理失败时自动退回未模糊的原图。`home/common/cli.nix` 补装 `imagemagick`（脚本依赖 `magick` 命令；pywal.service 内使用 `${pkgs.imagemagick}/bin/magick` 绝对路径，不依赖服务 PATH）
- **Rofi 壁纸背景加半透明遮罩**（`home/common/rofi/config.rasi`）: 壁纸直接作为背景时列表文字在浅色区域难以辨认。改为：`background-image: @current-image` 从 mainbox 移到 `window` 层，`mainbox` 叠加 `rgba(30, 30, 46, 0.72)` 遮罩，`inputbar` / `button` 叠加 `rgba(24, 24, 37, 0.85)`。rofi 的绘制顺序是 window 背景图 → 子元素背景色，因此该方法能实现真正的半透明压暗（若把 `background-color` 与 `background-image` 写在同一个元素上，图片会盖住半透明色，遮罩无效）
- **`programs.neovim.extraLuaConfig` 在 HM 26.05 重命名为 `initLua`**（`home/common/editor.nix`）: 求值时报 *The option `programs.neovim.extraLuaConfig' ... has been renamed to `programs.neovim.initLua'*。已改为 `initLua`（内容仍写入 `~/.config/nvim/init.lua`；未开启 `sideloadInitLua`，因此是真正的 init.lua 而非 `--cmd dofile` 旁加载）。`extraConfig` 在本版本**未**改名，继续承载 Vimscript 设置

### Fixed
- **`bat` 配置使用了不存在的参数**（`home/common/editor.nix`）: 运行时报 `error: unexpected argument '--showFileNames' found`。HM 的 `programs.bat.config` 会把键**原样**拼成 `--<key>=<value>`（布尔 `true` 生成无值开关），不做驼峰转短横线，所以 `showFileNames` / `showGitChanges` / `showLineNumbers` 都被当成 bat 参数，而 bat 并没有这三个选项。修复：改为 bat 真实选项——`style = "numbers,changes,header-filename"`（分别对应行号、git 变更标记、文件名头部），`paging` / `decorations` 需要取值因此写成字符串 `"always"`
- **`SUPER + P` 电源菜单无法打开**（`home/common/hyprland.nix` / `home/common/niri.nix`）: 原绑定是 `rofi -show powermenu`，但 rofi 没有内置 `powermenu` mode（其 `modi` 只有 drun/run/window/ssh/filebrowser 等），运行会报 *Mode powermenu is not found*。改为调用新增的 `powermenu` 脚本；同时应用启动器改用 `rofi -show drun -replace -i`（`-replace` 避免重复实例叠加、`-i` 忽略大小写）
- **部署后 `home-manager` 命令不存在**（`home/common/cli.nix`）: 仓库只把 HM 作为 NixOS 模块引入（`home-manager.nixosModules.home-manager`），从未把命令行工具装进用户环境。现补装 `inputs.home-manager.packages.${system}.home-manager`——取自 flake input 而非 nixpkgs，保证与模块严格同版本（已核实 HM release-26.05 的 flake 暴露 `packages.<system>.home-manager`）。**注意**：flake 未导出 `homeConfigurations`，激活/回滚仍应使用 `sudo nixos-rebuild switch --flake .#<hostname>`，`home-manager switch` 没有对应输出会失败
- 核实 `hyperfine`：已存在于 `home/common/cli.nix`（nixpkgs 26.05 的 `pkgs/by-name/hy/hyperfine` 确认在库），无需改动

### Removed
- **移除 oh-my-rime RIME 配置**（`flake.nix` / `home/common/input.nix` / `modules/input-method/default.nix`）：WowType 已是唯一中文输入法引擎，因此删除 `oh-my-rime` flake input、`home/common/input.nix` 与 `fcitx5-rime` addon；同步更新所有文档与安装页

### Documentation
- **文档同步 Rofi 模块**: `docs/shortcuts.md` / `shortcuts_en.md` 更新启动器与电源菜单的实际命令，并新增「Rofi 启动器」小节（配置文件、外观、模组、电源菜单实现）；`docs/architecture.md` / `architecture_en.md` 的 `home/common` 目录树与模块表新增 `rofi.nix`；`README.md` / `README_en.md` 的 `home/common` 目录说明同步
- **文档同步 fastfetch 模块**: `docs/architecture.md` / `architecture_en.md` 的 `home/common` 目录树与模块表新增 `fastfetch.nix`，`shell.nix` 描述补充首次终端展示行为；`README.md` / `README_en.md` 的 `home/common` 目录说明同步
- **`cli.nix` 描述补充 `home-manager` 命令**（`docs/architecture.md` / `architecture_en.md`）
- **文档部署命令更正为与集成架构一致**: `README.md` / `README_en.md`、`docs/shortcuts.md` / `shortcuts_en.md`、`docs/migration.md` / `migration_en.md`、`docs/faq.md` / `faq_en.md`、`docs/architecture.md` / `architecture_en.md` 中所有 `home-manager switch --flake .#<username>@<hostname>` 更正为 `sudo nixos-rebuild switch --flake .#<hostname>`（本仓库将 Home Manager 作为 NixOS 模块集成，flake 只导出 `nixosConfigurations`）；`docs/faq.md` / `faq_en.md` 新增问答，说明该报错的原因与 `home-manager` 命令的查询用途；同一批错误命令也存在于 `hl4w-install/index.html` / `index_en.html` 安装页，已一并更正（含删除无效的 `home-manager rollback`）
- **FAQ 回滚说明更正**: `docs/faq.md` / `faq_en.md` 中的 `home-manager rollback` 在集成模式下不存在（HM 没有独立代），删除该命令并说明「用户配置（`home/`）随系统代一起回滚」，仅保留 `home-manager generations` 只读查询

## [v0.0.6] - 2026-11-11
### Added
- **VMware Workstation 虚拟机支持**（`modules/services/virtualisation.nix`）: 新增 `virtualisation.vmware.guest.enable = lib.mkDefault true`（open-vm-tools），提供 vmtoolsd 分辨率自适应、剪贴板共享、拖放、时间同步，方便在 VMware 虚拟机中测试桌面。GL 链路本身无需改动：内核自带 `vmwgfx` 模块 + `hardware.graphics.enable = true` 的 Mesa（含 VMware svga Gallium 驱动），Hyprland 可直接走 3D 加速；前提是宿主机 Workstation 勾选「显示器 → Accelerate 3D graphics」。非 VMware 物理机上 vmtoolsd 检测不到 hypervisor 会自行退出，可用 `mkDefault` 在主机配置中覆盖关闭

### Documentation
- **全面同步文档到 Hyprland 0.55 Lua 配置与 Neovim 新 API**:
  - `docs/shortcuts.md` / `shortcuts_en.md`: 键位表按实际配置重写——「窗口焦点移动」更正为「窗口移动」（实际 dispatcher 是 `hl.dsp.window.move`）；全屏由非法的 `Super + F11` 改为 `Super + Shift + Return`；删除已注释的伪全屏行；鼠标绑定更正为 `Super + 左/中/右键`；补充 Lua dispatcher 列与 Niri 实际键位（`Super + Shift + Return` 终端、`Super + D` 启动器）
  - `docs/migration.md` / `migration_en.md`: 新增「Hyprland 0.55 Lua 配置迁移」章节，含 hyprlang → Lua 语法对照表、HM 写法示例、`hyprctl reload` / `hyprctl config -h` 验证方法与回退说明；「Hyprland 问题」补充 Lua 报错排查
  - `docs/architecture.md` / `architecture_en.md`: 更新 `hyprland.nix`（Lua 配置）、`theme-hyprland.nix`（嵌套表合并）、`editor.nix`（withPlugins + `vim.lsp.config`）、`dev-lsp.nix`（补 Nix 工具）描述；目录树补 `pywal.nix`；「鼠标侧键配置」改为当前实际的 `settings.bind` + `{ mouse = true; }` 写法
  - `docs/faq.md` / `faq_en.md`: Hyprland 配置格式、配置文件位置与 Lua 报错排查已更新
  - `docs/glossary.md` / `glossary_en.md`: 新增「Lua 配置」「调度器（dispatcher）」「工作区」三个规范术语
  - `README.md` / `README_en.md`: 特性列表标注 Hyprland 0.55 起 Lua 配置格式；`home/common` 目录说明更新为 `theme-gtk` / `theme-hyprland` / `pywal`

### Fixed
- **nvim-lspconfig 弃用警告: `require('lspconfig')` framework is deprecated**（`home/common/editor.nix`）: 该框架将在 nvim-lspconfig v3.0.0 移除。5 个 server（nil_ls / clangd / gopls / pyright / rust_analyzer）的 `require('lspconfig').X.setup({...})` 迁移到 Neovim 0.11+ 内置 API：有自定义 settings 的用 `vim.lsp.config('name', {...})`（默认 cmd/root_dir 仍由 runtimepath 上的 nvim-lspconfig 插件提供），最后统一 `vim.lsp.enable({...})` 启用。omnifunc 由 Neovim 在 LspAttach 时自动设置，重复的 on_attach 样板（5×3 行）整体删除
- **Nix LSP 二进制缺失**（`home/common/dev-lsp.nix`）: `nil_ls` 配置早已存在但 `nil` / `nixpkgs-fmt` 从未装进 `home.packages`，补装（其余 server 二进制 clang-tools/gopls/pyright/rust-analyzer 已在列表中）
- **Neovim 启动报 `module 'nvim-treesitter.configs' not found`**（`home/common/editor.nix`）: nixpkgs 26.05 的 `nvim-treesitter` 跟踪上游重写的 `main` 分支，旧的 `require('nvim-treesitter.configs').setup({ ensure_installed = ..., highlight = ... })` 模块已整体移除。由于解析器已由 Nix 的 `withPlugins` 随包安装（无需 `ensure_installed`），高亮改用 Neovim 0.12 内置 API：FileType autocmd 里 `pcall(vim.treesitter.start)`，无解析器的文件类型静默跳过

## [v0.0.6] - 2026-11-10
### Fixed
- **Neovim 启动报 `E492: 不是编辑器的命令: require('nvim-treesitter.configs')`**（`home/common/editor.nix`）: `programs.neovim.extraConfig` 的内容会被写入 Vimscript 文件（`init.vim`，由 `init.lua` 通过 `:source` 加载），而其中直接混入了 `require(...)` Lua 代码，Vimscript 上下文不认识 `require` 命令。修复：Vimscript 设置保留在 `extraConfig`，全部 Lua 代码（treesitter、LSP、autocmd）移入 `programs.neovim.extraLuaConfig`（该选项内容直接进入 `init.lua` 的 Lua 上下文）。顺带把 `nvim-treesitter` 换成 `nvim-treesitter.withPlugins`（18 个语法解析器随 Nix 二进制缓存一起安装），避免首次启动时 `ensure_installed` 从 github 下载/编译解析器（国内网络不可达，与此前移除 nvim-cmp 链同理）
- **Hyprland 0.55 Lua 配置中已移除/非法的键**（`home/common/hyprland.nix` / `home/common/theme-hyprland.nix`）: Lua 迁移后 `hyprctl reload` 报 4 个错。修复：`general.no_wallpaper` 在 0.55 已移除（壁纸归 hyprpaper 管理），删除；`decoration.blur.new_windows` 在 0.55 已移除（blur 对所有新窗口默认生效），删除；`general.col.*_border = "rgba(34, 197, 94)"` 颜色格式非法——Hyprland 只接受十六进制 `rgb(rrggbb)` / `rgba(rrggbbaa)`，不接受逗号分隔十进制，改为 `rgb(16c55e)` / `rgb(475569)`（色值不变）

### Added
- **`pywal.service` systemd 用户服务**（`home/common/pywal.nix`）: 登录时自动从当前壁纸生成配色。oneshot 类型 + `RemainAfterExit=true`，优先 `wal -R` 恢复上次配色，失败则 `wal -i` 从当前壁纸提取。供 `wallpaper-watcher.service` 通过 `Requires`/`After` 依赖，确保壁纸监听启动前已有配色缓存

### Changed
- **Hyprland 配置迁移到 0.55 官方 Lua 格式**（`home/common/hyprland.nix` / `home/common/theme-hyprland.nix`）: Hyprland 0.55 起官方配置格式为 Lua，`$XDG_CONFIG_HOME/hypr/hyprland.lua` 存在时会直接忽略同目录的 `hyprland.conf`（hyprlang 只保留 1-2 个 release 的兼容期）。Home Manager release-26.05 的 hyprland 模块原生支持 `configType = "lua"`（生成 `hyprland.lua` 与指向包内 stubs 的 `.luarc.json`），因此把 `configType` 由 `"hyprlang"` 改为 `"lua"`，并按官方 settings 映射规则重写：
  - 节配置 `general` / `input` / `misc` / `animations` 收敛为单次 `hl.config({ ... })`（`settings.config`）；`decoration` 与 `general.col` 由 `theme-hyprland.nix` 以嵌套表追加，依赖 HM 的深层 attrset 自动合并
  - `bezier` → `hl.curve("overshoot", { type = "bezier", points = {{0.4, 1}, {0.2, 1}} })`；`animation = [ ... ]` → 每条一次 `hl.animation({ leaf = ..., speed = ..., bezier = ... })`
  - `windowrulev2` → `hl.window_rule({ name = ..., match.class = ..., float = true })`
  - `bind` → `hl.bind(key, dispatch)`：键位语法改为修饰键之间用 `" + "` 连接，dispatcher 改为 `hl.dsp.*`（`window.close` / `exec_cmd` / `window.move` / `window.resize` / `window.float` / `window.fullscreen` / `window.swap` / `focus`）
  - `bindm` 在 0.55 中已并入 `hl.bind`，鼠标绑定改为传第三参数 `{ mouse = true; }`（`window.drag()` / `window.resize()`）
  - 原先非法的 `"SUPER, FULL, fullscreen"`（`FULL` 不是合法 keysym）改为 `SUPER + SHIFT + RETURN` 切换全屏
  - 工作区 1-5 的切换/移动共 10 条绑定改由 `lib.concatMap` 批量生成

### Fixed
- **Starship `git_status` 使用不存在的 `unstaged` 键**（`home/common/shell.nix` + 4 个壁纸脚本）: 交互式 shell 报 `[WARN] - (starship::config): Error in 'GitStatus' at 'unstaged': Unknown key (Did you mean 'modified'?)`。Starship 的 `git_status` 模块没有 `unstaged` 键，工作区未暂存改动对应的是 `modified`。修复 `shell.nix` 的 `programs.starship.settings.git_status`，并同步 `scripts/wallpaper-color{,_en}.sh`、`scripts/wallpaper-watcher{,_en}.sh` 中生成的 starship 配置模板；顺带移除同处无效的 `unmerged` 键（Starship 用 `conflicted` 表示冲突）
- **`wallpaper-watcher.service` 启动失败: `Unit pywal.service not found`**（`home/common/pywal.nix` + `home/common/wallpaper-watcher.nix`）: 之前 `Requires = [ "pywal.service" ]` 引用了不存在的 unit。正确做法是**定义** `pywal.service` 而非删除依赖。修复：新增 `pywal.nix` 定义该服务，恢复 `wallpaper-watcher.nix` 的 `After`/`Requires` 依赖
- **Hyprland 修饰键写法错误 `SUPER S` → `SUPER SHIFT`**（`home/common/hyprland.nix`）: 原配置 `"SUPER, S, H, resizeactive, ..."` 把 `S` 放在了 key 位，导致 dispatcher 被解析成 `H`/`1`（即之前 `Invalid dispatcher, requested "h"/"1"` 的根因之一）。`S` 也不是合法的 Hyprland 修饰键别名，合法名是 `SHIFT`，因此改为 `"SUPER SHIFT, H, resizeactive, ..."`，涉及窗口缩放 4 行、移动窗口到工作区 5 行、`swapnext` 1 行
- **Hyprland 方向 dispatcher 参数需全名（`left/down/up/right`）**（`home/common/hyprland.nix`）: 构建通过后首次进 Hyprland 报 `Invalid dispatcher, requested "h"/"j"/"k"/"l"/"1" does not exist`。Hyprland 0.55+ 把 `movefocus` 的方向参数从缩写 `l/d/u/r` 改为全名 `left/down/up/right`。修复 4 行：`"SUPER, H, movefocus, l"` → `"SUPER, H, movefocus, left"` 等
- **`qutebrowser` 被标记 insecure 导致求值失败**（`home/common/apps.nix`）: 报 `Refusing to evaluate package 'qutebrowser-3.7.0' ... because it is marked as insecure`（上游理由：*Still accepts eMudhra TLS certs*）。`qutebrowser` 位于 `home/common/apps.nix`，走 Home Manager 的独立 nixpkgs 实例，因此放行规则就近声明在该 HM 模块内（不写进 `flake.nix`，也不写系统级）。修复：新增 `nixpkgs.config.permittedInsecurePackages = [ "qutebrowser-3.7.0" ]`。该列表按 `<name>-<version>` 精确匹配，qutebrowser 升级后版本号变化需同步更新
- **移除 Neovim 补全插件链**（`home/common/editor.nix`）: `nvim-cmp` / `cmp-nvim-lsp` / `cmp-buffer` / `cmp-path` 需从 `github.com` 拉源码，而 `cache.nixos.org` 与国内镜像均缺少 `vimplugin-cmp-nvim-lsp-0-unstable-2025-11-13` 等新版本的二进制缓存，Nix 回退到源码下载后 curl 超时（重试 4 次各 21 秒），连带 `neovim` → `home-manager-path` → `home-manager-generation` → `etc` → `nixos-system` 全链失败。LSP 能力保留（`nvim-lspconfig` 仍在，补全靠 Neovim 0.12 内置 `vim.lsp.omnifunc`）
- **`steam` 注释停用**（`home/hosts/desktop/default.nix`）: 与 discord 同理，steam 是 unfree 包且需从境外 CDN 下载大量运行时（Steam Runtime、重定向后的 depot），国内网络易超时并连带 `home-manager-generation` 全链失败。改为注释停用，保留 flatpak 替代方案说明
- **`i18n.extraLocales` 缺少 charmap 后缀导致 `glibc-locales` 构建失败**（`modules/system/default.nix`）: 构建时报 `Error: unsupported locales detected: en_US.UTF-8 / zh_CN.UTF-8`。`extraLocales` 的每一项必须是 `locale/charmap` 格式（`en_US.UTF-8/UTF-8`），裸写 `en_US.UTF-8` 会被 glibc-locales 的 `supportedLocales` 校验拒绝。原注释「仅 locale 名，不含编码段」是错误认知，已修正为 `zh_CN.UTF-8/UTF-8` 与 `en_US.UTF-8/UTF-8`。连带失败项（`hm-session-vars.sh`、`hm_environment.d10homemanager.conf`）随 locale 修复一并通过
- **`discord` 下载源在国内网络不可达导致构建失败**（`home/hosts/desktop/default.nix`）: `stable.dl2.discordapp.net` 连接超时（curl 重试 4 次各 21 秒后放弃），进而连带 `home-manager-path` → `activation-script` → `home-manager-generation` → `etc` → `nixos-system` 全链失败。这属于网络环境问题而非配置错误。修复：从 desktop 的 `home.packages` 移除 `discord`（保留注释说明原因与替代方案：flatpak 或官方 AppImage）

## [v0.0.6] - 2026-11-09
### Fixed
- **`wayland.windowManager.niri` 在 HM release-26.05 中不存在**: 查 `modules/services/window-managers/` 目录确认有 `hyprland.nix` 但无 `niri.nix`。`home/common/niri.nix` 和 `theme-niri.nix` 改用 `xdg.configFile."niri/config.kdl".text` 直接生成 KDL 格式配置（niri 原生配置格式）；配色合并进 `niri.nix`（KDL 是单一文件，不能多模块 merge），删除 `theme-niri.nix`；更新 `laptop.nix` imports
- **desktop 下的 hyprland / dms / kde-agent 调试，已经通过 `nix build`**: 经过约 20 处修复（infinite recursion、26.05 选项/包名变更、整数插值、环境变量冲突等），`nixosConfigurations.nixos`（desktop 主机）的 flake 构建首次成功。下一阶段开始逐主机调试 laptop 与 server
- **`QT_QPA_PLATFORMTHEME` 手动设置与 `qt.platformTheme = "gnome"` 冲突**（`modules/desktops/unified-theme.nix`）: NixOS 的 `qt` 模块启用后会自动把 `environment.variables.QT_QPA_PLATFORMTHEME` 设为 `platformTheme` 的值（`"gnome"`），我们手动设了 `"gtk3"` 就产生冲突定义。删除手动那行，让 qt 模块统一管理
- **`liberation-fonts` 包名已改**（`modules/system/fonts.nix`）: nixos-26.05 里 Liberation 字体包名是 `liberation_ttf`（带下划线），原名 `liberation-fonts` 不存在
- **`XDG_DATA_DIRS` 字符串与列表形式冲突 + 重复定义**（`modules/system/fonts.nix` / `modules/desktops/unified-theme.nix`）: NixOS 26.05 的 display-manager 模块把 `XDG_DATA_DIRS` 定义为**列表**，而我们两个模块用的是**冒号分隔字符串**。导致 (1) `either (listOf str) str` 类型检查失败；(2) 字符串定义不支持合并 → "defined multiple times while expected to be unique"。改为列表后，三个模块的 `XDG_DATA_DIRS` 自动拼接
- **`theme-switch` 脚本里整数选项插值未 `toString`**（`modules/desktops/unified-theme.nix`）: `writeScriptBin` 的脚本字符串里 `${startDay}`（int 6）/ `${startNight}`（int 18）直接插值——Nix 不允许 `"${整数}"`，报 `cannot coerce an integer to a string: 6`。trace 挂在 `environment.etc.dbus-1.source` 是因为 dbus 模块的 `serviceDirectories` 会强制求值整个 `environment.systemPackages`，而 `theme-switch` 就在里面。修复：用 `${toString startDay}`。**续坑**：修复注释时在 `''...''` 字符串内写了 `# ... ${startDay} ...`，Nix 对 indented string 里**所有** `${...}` 都插值（包括注释行），又炸了一次。最终用 `''${` 转义注释里的字面量
- **Home Manager 独立 nixpkgs 实例也需 allowUnfree**（`flake.nix`）: 系统级 `nixpkgs.config.allowUnfree = true` 只作用于 NixOS 主配置，HM 有独立的 nixpkgs 实例。在 `mkHost` 里加 `home-manager.sharedModules = [ { nixpkgs.config.allowUnfree = true; } ]` 让 HM 也允许 Steam/Discord 等非自由包
- **`qt.platformTheme = "gtk3"` 枚举值已移除**（`modules/desktops/unified-theme.nix`）: nixos-26.05 只接受 `"gnome"`/`"gtk2"`/`"kde"`/`"lxqt"`/`"qt5ct"`，`"gtk3"` 已删（Qt 6 原生支持 GTK 3 集成）。改为 `"gnome"`，语义等价
- **移除多余的 `services.dbus.enable = true`**（`shell-dms.nix` / `shell-noctalia.nix`）: NixOS 26.05 桌面环境模块会自动拉取 dbus，显式设置属于冗余。注：最初误以为这是 `cannot coerce an integer to a string: 6` 的根因，实际真因是 `theme-switch` 的整数插值（见上），但移除冗余显式启用本身也是对的
- **`environment.etc."skel/.wallpapers".recursive` 已移除（26.05）**: `modules/desktops/unified-theme.nix` 里 `environment.etc.submodule` 默认对目录 source 做递归复制，`.recursive = true` 选项在 26.05 被移除。删掉
- **`home/common/git.nix` 的 git 选项重命名（HM 26.05）**: `userName`/`userEmail`/`extraConfig` 已合并进 `settings.submodule`。改为 `settings.user.name`/`settings.user.email`/`settings.{其余}`
- **`home/common/shell.nix` 的 `programs.zsh.initExtra` 已废弃（HM 26.05）**: 改为 `programs.zsh.initContent`。**注意**：Bash 没改，还是 `initExtra`
- **`steam` 等 unfree 包被拒绝求值**: 加 `nixpkgs.config.allowUnfree = true` 到 `modules/system/default.nix`，允许 Steam、Discord 等非自由软件。之前无限递归导致从没走到包求值阶段，所以一直没暴露
- **`home/common/apps.nix` 中 `wps-office-cn` 不在顶层**: 删掉（NixOS 官方仓库不包含 WPS Office）
- **`home/common/apps.nix` 中 `nemo-extensions` 不在顶层**: 删掉，需要时可通过 Cinnamon/Nemo 模块配置
- **`home/hosts/desktop/default.nix` 中 `kdenlive` 不在顶层**: nixos-26.05 里 kdenlive 不在顶层 pkgs。删掉（需要时可通过 `pkgs.kdePackages.kdenlive` 或指定 Qt 版本）
- **`home/common/dev-lsp.nix` 中 `clangd` 不是独立顶层包**: `clangd` 是 `clang-tools` 包里的二进制，`clang-tools` 已在列表里。删掉重复/不存在的 `clangd`
- **`theme-hyprland.nix` / `theme-niri.nix` 里 config 引用又触发 infinite recursion**: 拆文件时注释写了「放在 config 块内部」但实际根本没包进 `config = { ... }`，而是直接写在模块返回值顶层表达式里，还引用了 `config.wayland.windowManager.hyprland.settings or {}` 来做手动 merge。两个教训：
  1) **attrset 自动合并替代手动 merge**：HM 模块框架会自动合并同名 attrset，不需要先读 config 再用 `lib.mkMerge` 手动拼接。hyprland.nix 写了 `settings = { general = {...}; decoration = {}; }`，theme-hyprland.nix 写 `settings = { general = { col.* = ... }; decoration = { rounding = 12; ... }; }`，框架自动 merge 两个 general 和两个 decoration
  2) **彻底不引用 config**：既然 option 存在由 imports 顺序保证，配置合并由框架自动处理，主题文件完全不需要 config 参数。重写为纯 attrset，0 个 config 引用
- **`pkgs.gnome.gnome-themes-extra` / `pkgs.gnome.adwaita-icon-theme` 已搬到顶层**: nixos-26.05 的 gnome scope 里这两个包已经不存在，直接用顶层 `pkgs.gnome-themes-extra` / `pkgs.adwaita-icon-theme`。涉及 `home/common/theme-gtk.nix`、`modules/desktops/desktop.nix`、`modules/desktops/unified-theme.nix` 共 3 个文件
- **`home/common/editor.nix` Neovim 插件列表里 `nixvim` 和 `nix-syntax-vim` 不存在**: 两个都不在 nixos-26.05 的 `pkgs.vimPlugins` 里。已删除
- **`home/common/editor.nix` Neovim 插件列表里 `autopairs-nvim` 不存在**: nixos-26.05 分支的 `pkgs.vimPlugins` 里根本没有 `windwp/nvim-autopairs`（neovim 0.10+ 有内置配对，可后续按需替代），直接删掉
- **`home/common/editor.nix` Neovim 插件列表里 `lspconfig` 未定义**: `pkgs.vimPlugins` 里没有叫 `lspconfig` 的包，正确名字是 `nvim-lspconfig`（插件列表末尾已存在）。删掉重复/不存在的 `lspconfig`
- **`modules/services/network.nix` 中 `networking.useDHCP` 与 networkmanager 冲突**: NixOS 26.05 的 `networking.networkmanager.enable = true` 会自动把 `networking.useDHCP` 设为 `false`（NetworkManager 自己管理 DHCP），我们手动设了 `useDHCP = true` 就导致冲突定义。删除那行即可
- **`home/common/theme-gtk.nix` 中 `xdg.iconTheme` 选项不存在**: Home Manager release-26.05 的 `xdg` 模块（`modules/misc/xdg.nix`）只有 base directories（`cacheHome`/`configHome`/`dataHome`/`binHome`/`stateHome`）和 session variables 相关选项，**从来没有 `iconTheme`**。图标主题统一由 `gtk.iconTheme` 设置（已配置为 Papirus-Dark）。这个错误选项从 `unified-theme.nix` 原样搬过来，之前一直被 infinite recursion 掩盖没暴露。现删除整个 `xdg.iconTheme` 块

## [v0.0.6] - 2026-11-05
### Fixed
- **`modules/desktops/*.nix` 与 `modules/input-method/default.nix` 中 `lib.mkIf` 放在模块顶层导致 infinite recursion**: 模块顶层的 `lib.mkIf config.desktop.windowManager / shell / enableInputMethod` 被 desktop.nix 的 `imports` 列表求值时触发循环依赖：求值 module function → 解析 mkIf 的 config 条件 → config 是惰性 thunk → 需要合并所有模块 config 才能解析 → 又回到这里。NixOS 报错提示的正是这种模式（*"reference `config` in `imports`"*）。修复：把 `lib.mkIf` 全部挪进 `config = lib.mkIf ... { ... }` 块内部，模块顶层只返回纯 `{ config = ... }` 结构，NixOS modules 框架会在合并 config 之后才求值 mkIf 条件，此时 config 值已确定。涉及 `hyprland.nix`、`niri.nix`、`shell-dms.nix`、`shell-noctalia.nix`、`input-method/default.nix` 共 5 个文件
- **`home/common/unified-theme.nix` 选项不存在时的 unmatched definition + 理论循环风险**: 两次迭代后才收敛到"三层防护"方案：
  1) **层 1（属性存在性）**：`// optionalAttrs (config.wayland.windowManager ? hyprland)` —— 模块顶层用 `?` 只检查 attrset key 存在性（不展开 config thunk 值，安全不循环），HM 模块未加载时整个 option 不拼入返回值，从根源避免 unmatched definition
  2) **层 2（值启用标记）**：option 值内部 `lib.mkIf (config.wayland.windowManager.hyprland.enable or false)` —— 模块已加载但 enable=false 时值为空
  3) **层 3（已有配置兜底）**：`(...settings or {}).decoration or {}` 多级 `or {}` 读已有配置做 merge
  之前两次尝试：(a) 原始代码 `// optionalAttrs (config.xxx && config.xxx.enable)` 在顶层展开 config 值（理论循环风险）；(b) 上次把条件全挪到 option 值内部，但 option 不存在时赋值语句仍发生（`_type = "if"` 导致 unmatched definition）。同时修正 `workspace-strip` 为字符串属性名 `"workspace-strip"`（连字符非合法 Nix 标识符）
- **`home/common/niri.nix` 多余的 `settings.xwayland` 键**: Niri 的 XWayland 支持内建，不需要也不存在 `xwayland` 配置节，整个块已删除
- **`modules/system/default.nix` 中 `/boot/loader/entries` 的 tmpfiles 规则有破坏性**: `tmpfiles.rules = [ "d /boot/loader/entries - - - - 3" ]` 的 age 字段无单位时按秒解析，**每次开机都会删掉系统刚写入的所有引导条目**，轻则引导菜单空、重则无法引导。已删除该 tmpfiles 规则，保留 `boot.loader.systemd-boot.configurationLimit = 3` 让 systemd-boot 自身管理版本数量
- **`wayland.windowManager.hyprland.keybinds` / `binds` 不存在**: Home Manager 的 hyprland 模块没有 `keybinds`、`binds` 选项，报 `The option 'home-manager.users.<user>.wayland.windowManager.hyprland.binds' does not exist`。快捷键与鼠标绑定统一改为 `settings.bind` / `settings.bindm` 列表（Hyprland 原生 `bind` / `bindm` 指令，键位与动作不变）；同时删除 `settings.xwayland.enable`（XWayland 由系统级 `programs.hyprland.xwayland.enable` 控制），`windowrulev2` 条目去掉多余的 `rule = ` 前缀
- **`programs.zsh.prompt` 不存在**: Home Manager 的 zsh 模块没有 `prompt` 选项，报 `The option 'home-manager.users.<user>.programs.zsh.prompt' does not exist`。已删除该行，提示符统一由 `programs.starship.enable` + `enableZshIntegration` 接管
- **`home/common/shell.nix` 别名键名语法错误**: 报 `syntax error, unexpected '.', expecting identifier or 'or' or '${' or '"'`。`cd..`、`..`、`...` 不是合法的 Nix 标识符（`.` 非标识符字符，`...` 是函数参数的省略号记号），改为字符串属性名 `"cd.."` / `".."` / `"..."`；系统级 `environment.shellAliases` 键名经核对无需改动
- **核实 `qt6Packages` 包名（对照 nixos-26.05 官方源码）**: 逐一核对代码中的 `qt6Packages.*` 引用。`qt6-packages.nix` 作用域文件与 `qt6` 核心模块合集中均无 `adwaita-qt`（它只是 by-name 顶层包），因此删除 `modules/desktops/desktop.nix` 的 `qt6Packages.adwaita-qt`，保留已有的 `adwaita-qt`；`qt6Packages.fcitx5-qt`、`qt6Packages.fcitx5-chinese-addons`、`qt6Packages.fcitx5-configtool` 确认存在于该作用域内，保持原样未改动
- **`home/common/unified-theme.nix` 模块返回值顶层表达式引用 config 导致 infinite recursion（最终根因修复）**:
  - 之前用 `? hyprland`（只查 key 不展开值）+ `option 值内部 lib.mkIf` 两层防护，以为已经安全——**实测仍触发循环**
  - **根因重新定位**：NixOS modules 框架在构建 config thunk 时，需要先拿到**所有模块的返回值表达式**（attrset 字面量）才能开始合并；`unified-theme.nix` 的返回值是 `{ gtk = ... } // optionalAttrs (config.wayland.windowManager ? hyprland) { settings = ... }`——框架拿到这个表达式后要对 `//` 求值，右侧的 `optionalAttrs` 需要求值 `config.wayland.windowManager ? hyprland`，而 config thunk 还没构建完（框架正在收集返回值！）→ **循环**
  - 关键认知：**在模块 function 的返回值顶层表达式里（不在 `config = { ... }` 块内），任何对 config 的引用——哪怕是 `? xxx` 这种看似惰性的 attrset key 检查——都可能触发循环**
  - **最终方案：拆文件 + 主机 imports 层面决定**：
    1. `home/common/theme-gtk.nix`（纯 GTK/XDG，不引用 config，无条件导入）
    2. `home/common/theme-hyprland.nix`（Hyprland 配色，config 块内部 `lib.mkIf`，由 desktop.nix 显式导入——此时 hyprland HM 模块已在 imports 里，option 一定存在）
    3. `home/common/theme-niri.nix`（Niri 配色，同上，由 laptop.nix 显式导入）
    4. 删除 `home/common/unified-theme.nix`
    5. 更新 `install.sh` / `install_en.sh` 对应输出

## [v0.0.6] - 2026-11-04
### Fixed
- **flake.nix 顶层 let 语法 + flake evaluator 拒绝 let 包裹顶层 attrset**: 连续两次尝试失败。第一次把 `let ... in { ... }` 写在 attrset 内部作为属性之间的语句，Nix 报 `syntax error, unexpected 'let', expecting 'inherit'`；第二次虽然把 `let ... in` 移到了最顶层，但 flake evaluator 仍然拒绝（它要求 flake.nix **顶层表达式必须是纯 attrset**）。最终修复：顶层回到纯 `{ ... }`，`nixConfig` 直接内联 substituters / trusted-public-keys，`outputs` 的 inner let 里重新定义这两个数组给 specialArgs 消费。文件顶部注明这个 flake evaluator 约束
- **Nix 选项路径错误**: `modules/desktops/unified-theme.nix` 的 SDDM 配置用了 `services.sddm`（NixOS 26.05 中不存在），改为 `services.displayManager.sddm`；同时修正 `config.services.sddm.enable` → `config.services.displayManager.sddm.enable`。此错误会导致 Nix 求值直接失败
- **`nixosConfigurations.<host>` 不存在**: 报错 `flake ... does not provide attribute 'nixosConfigurations.my-hostname'` 的根因是 flake.nix 的 `nixosConfigurations` 为空集合，主机条目只能由 `install.sh` 在仓库根目录运行时写入；`my-hostname` 仅为文档占位符。`install.sh` / `install_en.sh` 新增自动定位：按脚本自身路径（`BASH_SOURCE`）自动 `cd` 到仓库根目录，因此在任意目录下调用都能正确写入主机配置；仓库结构缺失（无 `flake.nix` / `hosts` / `home`）时立即报错退出
- **未启用 flakes 环境下安装失败**: 报 `experimental Nix feature 'nix-command' is disabled`。`install.sh` / `install_en.sh` / `update.sh` / `update_en.sh` 内所有 nix 调用统一走 `NIX=(nix --extra-experimental-features "nix-command flakes")`，不再依赖目标环境的 `nix.conf`；`setup-disk.sh` / `setup-disk_en.sh` 的安装指引补充 `sudo NIX_CONFIG='experimental-features = nix-command flakes' nixos-install --flake .#<host>` 写法；FAQ 新增该报错的三类处理方式
- **`imports` 中的 `lib.mkIf` + 裸路径导致 path 类型定义错误**: 报 `trying to define a value of type 'path' rather than an attribute set for the option ''`。`imports` 元素里的 `(lib.mkIf cond ./x.nix)` 会把路径当作模块定义下发，模块系统无法处理。改为 `imports = [ ... ] ++ lib.optional cond ./x.nix`（`imports` 支持路径项与列表拼接，但不支持嵌套列表）
- **flake `nixConfig` 下发 `auto-optimise-store` 的警告**: 该设置为 restricted setting，客户端会被忽略并输出 `ignoring the client-specified setting 'auto-optimise-store'`。已从 `nixConfig` 移除，统一由 `modules/system/default.nix` 的系统级 `nix.settings` 设置
- **`undefined variable 'config'`**: `modules/desktops/unified-theme.nix` 与 `home/common/unified-theme.nix` 使用了 `config` 但函数参数只声明了 `{ pkgs, lib, ... }`，现补上 `config`；同时删除 `modules/desktops/unified-theme.nix` 顶部未被引用的 `let` 块（`getThemeMode` 脚本与 `lib.mkDefault` 变量）
- **SDDM 不存在选项与过时包名**: 报 `The option 'services.displayManager.sddm.greeterEnvironment' does not exist` 等价问题。26.05 的 `services.displayManager.sddm` 仅有 `enable`/`package`/`theme`/`settings`/`wayland`/`autoLogin` 等 11 个选项，`displayServer` 与 `greeterEnvironment` 均不存在：`sddm.nix` 删除 `displayServer`（由 `wayland.enable` 决定），`unified-theme.nix` 删除整个 greeter 环境变量块。另修正包名：`libappindicator-gtk3`（已从 nixpkgs 移除）→ `libayatana-appindicator`，`networkmanager-applet` → `networkmanagerapplet`（DMS / Noctalia 两个模块）
- **`imports` 被写在 `config` 内导致求值失败**: 报 `The option 'imports' does not exist`，定义来自 `modules/desktops/desktop.nix`。`imports` 是模块级属性而非选项，不能出现在 `config` 块中。现将其提升到顶层，条件逻辑不再放在 `imports` 中（见下一条）；同时把 `environment.systemPackages` 中用 `lib.mkIf` 包裹的 polkit 代理包改为 `lib.optional`（列表元素不能是 `mkIf` 生成的属性集，否则会在包类型校验阶段失败）
- **`i18n.locales` 选项已移除**: 报 `The option 'i18n.locales' does not exist`。NixOS 24.11 起该选项被移除，`modules/system/default.nix` 改用 `i18n.extraLocales = [ "zh_CN.UTF-8" "en_US.UTF-8" ]`（值为 locale 名，不再包含 ` UTF-8` 编码段）
- **`boot.efi` 选项不存在导致求值失败**: 报 `The option 'boot.efi' does not exist`。`modules/boot/default.nix` 误用了 `boot.efi`（NixOS 无此选项）以及 `boot.loader.systemd-boot.efiSysMountPoint`（该选项实际位于 `boot.loader.efi`），现改为 `boot.loader.efi.canTouchEfiVariables` 与 `boot.loader.efi.efiSysMountPoint = "/boot"`，并删除无效的 `boot.efi.enable`
- **新建主机配置未被 Git 跟踪**: 报 `Path 'hosts/<host>/configuration.nix' in the repository "... " is not tracked by Git`。Nix 对 git 仓库中的 flake 只读取已跟踪文件，`install.sh` / `install_en.sh` 新增 `git_track()`，在生成主机配置、`flake.lock`、硬件配置后自动 `git add`，并在 `nix flake check` 前兜底；README 方式三与 FAQ 补充手动 `git add` 步骤
- **统一磁盘布局为 LVM**:
  - `setup-disk.sh` / `setup-disk_en.sh` 磁盘只划分 EFI 与数据两个分区（启用加密时数据分区为 LUKS2 容器），不再为 `/` 与 `/home` 单独分区；`/` 与 swap 统一为 LVM 逻辑卷，`/home` 位于 `/` 下
  - swap 逻辑卷大小随磁盘容量动态调整（取磁盘容量的 10%，限制 2–16 GiB），取代固定 16 GiB
  - 新增逻辑卷存在性校验，`pvcreate`/`lvcreate` 增加 `-y` 以支持重复执行

### Added
- **安装指南网站**: 新增 `hl4w-install/` 目录，包含中英双语独立 HTML 页面（`index.html` / `index_en.html`）。技术安装指南风格，带粘性侧边导航、三方式切换标签、步骤卡片、参数表、FAQ 折叠卡片、TOC 高亮与移动端自适应

### Changed
- **flake.nix 完整审计与注释增强**: 对照 NixOS 26.05 与 Home Manager release-26.05 官方规范完整审计 flake.nix（fetch HM 源码确认 `nixosModules.home-manager` 路径正确）；确认所有 inputs 版本对齐、oh-my-rime 源码输入消费链完整（flake inputs → extraSpecialArgs → home/common/input.nix）、specialArgs 的缓存配置变量被 modules/system/default.nix 实际消费；补充 USERNAME 占位符格式约束、extraSpecialArgs / specialArgs 双重 inputs 传递说明、空 nixosConfigurations 默认值与 mkHost 追加格式注释
- **oh-my-rime 默认改用 CNB 镜像源**: `inputs.oh-my-rime` 默认源由 `github:Mintimate/oh-my-rime/main` 改为 `git+https://cnb.cool/Mintimate/rime/oh-my-rime`（已核实镜像可访问、默认分支同为 `main`），GitHub 上游地址保留为并列注释以便切回；切换源后执行 `nix flake update oh-my-rime` 刷新锁文件条目。README、architecture、faq 同步更新说明
- **移除 GitHub Actions CI**: 删除 `.github/workflows/build.yml`（仓库当前不需要远端构建）；同步删除 architecture.md / architecture_en.md 的「持续集成」小节、README 目录树与文档索引中的 CI 提及

### Documentation
- **FAQ 重写**: 新增「重建 flake.lock」「添加自定义字体」「切换 Catppuccin flavor」「DMS Shell / Noctalia Shell 配置」等实用新问题；将之前分散的 5 个 CLI 工具单节（dust、duf、tokei、hyperfine、procs）合并为一张速查表；补充 install.sh 非交互模式参数说明；桌面 Shell 小节明确标注 `desktop.shell` 选项位置与模块名；壁纸颜色不生效新增完整排查清单；故障排除补充更多 NixOS 26.05 特有问题（如 kdePackages/qt6Packages 包名）
- **shortcuts 文档与实际配置对齐**: Hyprland 快捷键表改为物理键名（`Super + F11` 对应 Hyprland 内部键名 `FULL`）；浮动窗口规则明确 `class` 匹配；新增配置摘要（master 布局、gaps、动画、XWayland）；鼠标绑定表补充侧键透传说明；Niri 补充 workspace-strip 在顶部；整体新增"本文档与配置文件一一对应"声明与 `home-manager switch` 应用提示
- **梳理三种安装路径与脚本调用链**: README 方式一去除冗余的预先 clone 步骤（`setup-disk.sh` 内部会把仓库克隆到 `/mnt/etc/nixos` 并自行调用 `install.sh`），改为「ISO 直接下载 setup-disk.sh 执行 + cd 到 `/mnt/etc/nixos` 执行 `nixos-install`」；方式二补充完整的后续步骤（`nix flake update` 首次运行、`nix flake lock`/`nixos-generate-config --root /` 自动生成、`nixos-rebuild switch --flake .#<hostname>`、`home-manager switch`）；`setup-disk.sh`/`setup-disk_en.sh` 末尾提示明确标注仓库位置 `/mnt/etc/nixos`，避免用户在错误目录下执行 `nixos-install`
- **docs 全量同步磁盘布局与调用链**: `glossary.md` 逻辑卷条目更新为 `root`/`swap` 并说明 `/home` 位于 `/` 下；`migration.md` 硬件配置检查说明改为「根逻辑卷 `/dev/vg/root` / 交换逻辑卷 `/dev/vg/swap` / EFI 启动分区」；`architecture.md` 与 `faq.md` 初始安装示例补充 setup-disk.sh 内部自动 clone 到 `/mnt/etc/nixos`、调用 install.sh 完成主机配置与硬件生成的完整链路，ISO 场景不再要求预先 clone

## [v0.0.6] - 2026-11-02
### Fixed
- **脚本健壮性修复（`scripts/` 全部 14 个脚本）**:
  - `setup-disk.sh` / `setup-disk_en.sh` 重写：修正非加密路径 p3 与 p2 重叠、`mkswap` 在根分区挂载前执行、`/dev/sda` 分区名推导错误（改用 `part_name()` 函数）、重复 `mkfs`；加密流程增加密码二次确认；改用数组传参替代 `eval`
  - `setup-disk.sh` / `setup-disk_en.sh` 新增交互式选择：未传 `-T/-W/-S` 时在交互终端提示选择主机类型/窗口管理器/桌面 Shell（回车用默认值）；`-y` 或 stdin 非终端时回退默认 `desktop`/`hyprland`/`dms`；同时校验显式传入的取值，非法值直接报错
  - `clean.sh` / `clean_en.sh`：修复 `-s`/`-g` 参数互相清零导致「两个都不清理」的问题；`nix store gc` 改由 `sudo` 执行（store 属 root）
  - `update.sh` / `update_en.sh`：主机名自动回退；`-H` 缺少参数时报错；构建改用完整属性路径 `nixosConfigurations.<host>.config.system.build.toplevel`
  - `setup-direnv.sh` / `setup-direnv_en.sh`：改用 `nix profile install nixpkgs#direnv`（`nix-env -iA nixos.*` 在 flakes 环境不可用）；`.envrc` 不存在时跳过 `direnv allow`；写入 hook 前创建目录与文件
  - `wallpaper-color.sh` / `wallpaper-color_en.sh`：`find` 参数改为数组（原字符串拼接导致通配符永不匹配）；修正 `local name=$(...)` 变量声明；`wal -R` 失败不再中断；hyprpaper 应用壁纸改为全显示器写法，删除未经验证的 `noctalia-shell`/`dms-shell` 命令行参数；`-h` 不再要求 pywal
  - `wallpaper-watcher.sh` / `wallpaper-watcher_en.sh`：初始化 `LAST_CACHE_MODIFIED`（原未初始化导致数值比较报错）；pywal 壁纸路径直接读取 `~/.cache/wal/wal`；取色失败不再退出监听进程；检查间隔可通过 `WATCH_INTERVAL` 配置
  - `install.sh` / `install_en.sh`：`youruser` 占位符替换加入 sed 转义与替换后校验；`POWER_MANAGEMENT` 显式初始化；非交互模式（`-y`）缺失必需参数时直接报错而非阻塞提问；新增主机类型/窗口管理器/桌面 Shell/polkit 代理取值校验；`nixos-generate-config` 在安装介质下自动追加 `--root /mnt`；移除 Intel `i915.enable_psr=0` 内核参数；构建提示改用完整属性路径
- **修复 NixOS 与 Home Manager 模块边界混淆（致命级）**:
  - `wayland.windowManager.hyprland` / `wayland.windowManager.niri` 是 Home Manager 模块，在 NixOS 系统层不存在 → 重构：NixOS 层用 `programs.hyprland`/`programs.niri` 负责安装，详细配置移至 `home/common/hyprland.nix`/`niri.nix`
  - `gtk.*` / `xdg.iconTheme` 是 Home Manager 选项 → 从 `modules/desktops/unified-theme.nix` 移至 `home/common/unified-theme.nix`，系统层仅保留 `qt`/`services.displayManager.sddm`/`environment.*`
  - NixOS `qt` 模块仅支持 `enable`/`platformTheme`/`style`，移除不存在的 `qt.iconTheme`/`qt.font`
- **移除不存在的 NixOS 选项（致命级）**:
  - 删除 `security.pam.enableSSS = false` — NixOS 中不存在此选项
  - 删除 `security.faillock.enable = true` — NixOS 中不存在此选项
  - 删除 `programs.noctalia-shell.enable` / `programs.dms-shell.enable` — 是 Wayland shell 包，非模块选项
- **修复 Nix 语法错误（致命级）**:
  - `services.display-manager` → `services.displayManager`（连字符非合法 Nix 标识符，会被解析为减法）
  - `services.sddm` → `services.displayManager.sddm`（`services.sddm` 在 NixOS 中不存在，会导致求值失败）
- **修复 Hyprland 0.55 (NixOS 26.05) 兼容性**:
  - 移除 `hyprnix` flake input，使用 NixOS 原生模块
  - 添加 `configType = "hyprlang"`（0.55+ 默认 Lua）
  - `misc.xwayland = true` → `xwayland.enable = true`
  - 移除已废弃的 `hyprland-plugins.*` 和独立 `xwayland` 包
  - `kb_layout = "us,cn"` → `"us"`（"cn" 非有效 XKB 布局，中文由 fcitx5 处理）
- **适配 Home Manager 26.05**:
  - 添加 `home.stateVersion = "26.05"`（HM 26.05 起无默认值，必须显式设置）
  - `gtk.gtk4.theme` 不再默认镜像 `gtk.theme`，显式设置 `Adwaita-dark`
  - 修正 `gtk.theme.package`：`adwaita-icon-theme`（图标包）→ `gnome-themes-extra`（Adwaita 主题包）
- **修复弃用/移除的包名**:
  - `noto-fonts-cjk` → `noto-fonts-cjk-sans` + `noto-fonts-cjk-serif`
  - 移除已不存在的 `noto-fonts-emoji`（保留 `noto-fonts-color-emoji`）
- **修复 Home Manager 选项位置错误**:
  - `programs.yazi.shell.enableZoxideIntegration` → `programs.yazi.settings.shell.enableZoxideIntegration`（HM yazi 模块无顶级 shell 选项）
- **修复 install.sh 生成的 Home Manager 配置**:
  - 添加 `unified-theme.nix` 和对应 WM 模块（`hyprland.nix`/`niri.nix`）的导入
- **修复 Fcitx5 与 oh-my-rime 冲突**:
  - 移除系统级 `rime-data-*` 包
- **修复 wallpaper-watcher.nix 无效选项**:
  - 移除 `systemd.user.enable = true`（`Install.WantedBy` 已自动处理）
- **清理无效配置**:
  - 移除 `allowedUDPPorts = [ 80 443 ]`（HTTP/HTTPS 仅 TCP）
  - 移除独立 `nvidia-settings`（已包含在驱动中）
- **修复字体包引用导致构建失败**:
  - `fonts.nix` 的 `XDG_DATA_DIRS` 仍引用已被拆分的 `pkgs.noto-fonts-cjk` → 改为 `noto-fonts-cjk-sans` + `noto-fonts-cjk-serif`
- **修复 CI 与构建脚本**:
  - `.github/workflows/build.yml` 监听分支 `main` → `master`（与实际分支一致，否则 CI 永不触发）
  - `.github/workflows/build.yml` 构建目标 `nix build .#desktop`/`.#laptop`/`.#server`（不存在的 flake 输出）→ 先用 `nix flake check --no-build` 做求值检查，再动态发现 `nixosConfigurations` 并构建完整属性路径 `nixosConfigurations.<host>.config.system.build.toplevel`；未声明主机时仅告警并跳过构建
  - `.github/workflows/build.yml` 重写为单 job 流程：新增 `concurrency` 以取消同分支重复运行，主机列表通过 `env` 传递避免直接拼接进 shell，构建前统一执行求值检查
  - `.github/workflows/build.yml` 移除单独的 `nix flake lock` 步骤（建议将 `flake.lock` 提交到仓库以固定依赖版本），并启用 `auto-allocate-uids` 实验特性
  - `Makefile` 的 `switch-home` 硬编码占位符 `youruser@desktop` → 改为 `USER`/`HOST` 变量，支持 `make USER=<name> HOST=<host>`
  - `Makefile` 的 `build` 目标 `nix build .#$(HOST)`（不存在的 flake 输出）→ `nix build .#nixosConfigurations.$(HOST).config.system.build.toplevel`
- **移除系统层重复的主题环境变量**:
  - 删除 `GTK_THEME`/`GTK2_RC_FILES`/`QT_STYLE_OVERRIDE`/`XDG_ICON_THEME`（优先级高于 Home Manager 用户级配置，会覆盖 `gtk`/`xdg.iconTheme` 模块）
- **修复桌面 Shell 模块**:
  - `shell-dms.nix` 改用 NixOS 26.05 官方 `programs.dms-shell` 模块（自带依赖与 `dms.service` systemd 启动），不再裸装 `dms-shell` 包
  - `shell-noctalia.nix` 移除 26.05 已删除的 `blueberry` 包；`services.power-management.enable`（不存在）→ `powerManagement.enable`；补充 `services.upower.enable`；精简 `noctalia-shell` 包内已包装的运行时依赖

### Changed
- **明确 Shell 命名现状**: nixos-26.05 中 `dms-shell`/`noctalia-shell` 均未改名；上游 `dux-shell`（DMS 2.0）与 `noctalia` v5 属新包，26.05 稳定分支未回移，故保持现有命名
- **架构重构**: 窗口管理器详细配置从 NixOS 系统层移至 Home Manager 用户层，符合 NixOS 原生模块边界
- **简化 flake.nix**: 移除 `hyprnix` flake input
- **统一用户组声明**: `video`/`audio`/`docker` 组统一在 `hosts/common/default.nix` 中声明
- **统一终端浮动规则**: Hyprland windowrulev2 添加 `foot` 终端浮动规则
- **更新架构文档**: `architecture.md` 和 `architecture_en.md` 同步反映模块边界重构

### Documentation
- **新增术语对照表**: `docs/glossary.md` 与 `docs/glossary_en.md` 定义规范术语、代码标识符与书写规则
- **统一文档术语**: README、架构、FAQ、迁移与快捷键文档统一使用 `DMS Shell` / `Noctalia Shell`、`Home Manager`、`系统代`、`flake 配置名称` 等表述；`CHANGELOG` 保留历史表述不做回改
- **同步文档内容**: 架构文档更新 flake 输入（oh-my-rime 替代 hyprnix）与字体包名（`noto-fonts-cjk-sans`/`serif`），补充 glossary 文档索引与 `pkgs.lix` 写法；FAQ 与迁移文档补充 `setup-disk.sh` 安装路径、`nix flake update` 前置步骤、`nixosConfigurations` 完整构建属性路径及 `clean.sh` 参数；壁纸命令统一为 `wp-color -s/-d/-a/-l/-c`（删除不存在的 `wp-apply`/`wp-list`，修正 `wp-color -s` 无参数用法）；SDDM 选项路径修正为 `services.displayManager.sddm`；`powerManagement.cpuFreqGovernor` 去掉错误的 `services` 前缀；快捷键文档修正 Hyprland/Niri 配置位置为 `home/common/`，补充浮动规则（含 Foot）与键盘布局说明
- **文档示例通用化**: README、架构与 FAQ 中的 `setup-disk.sh` 示例改用 `<disk>`/`<hostname>`/`<username>` 占位符，并说明 `-T/-W/-S` 省略时交互选择、`-c` 关闭加密的用法
- **README 重排**: 特性按「桌面与外观 / 安装与系统 / 中文与办公 / 终端与开发」分组，新增「部署前验证」与「日常管理」小节，统一术语与完整属性路径说明并去除重复段落，中英文版结构保持一致
- **补充交互选择与 CI 说明**: README 与架构文档说明 `setup-disk.sh` 省略 `-T/-W/-S` 时的交互式选择与 `-y`/非终端回退规则；架构文档新增「持续集成」小节，说明 `build.yml` 的 `nix flake check --no-build`、动态主机发现与完整构建属性路径，并提示提交 `flake.lock`

## [v0.0.5] - 2026-06-16
### Added
- **GPL v3.0 许可证更新**: 验证并确认项目使用完整的 GNU General Public License v3.0
- **文档版本统一**: 更新所有文档文件版本号为 v0.0.5
  - `flake.nix` - Flake 入口文件版本更新
  - `docs/architecture.md` - 架构文档版本更新
  - `docs/architecture_en.md` - 架构文档（英文）版本更新
- **作者信息**: 在 README 文档和所有脚本文件中添加作者信息 "Author: Silas Zhang (2026)"
- **Bash Shell 支持**: 添加完整的 Bash 配置支持
  - 系统级安装和启用 Bash (`modules/system/default.nix`)
  - 用户级 Bash 配置 (`home/common/shell.nix`)
  - Starship 提示符集成 Bash
  - Bash 和 Zsh 共享相同的环境变量和别名配置
- **仓库名称更新**: 将仓库名称从 `nixfiles26` 改为 `nixfiles`
- **仓库 URL 更新**: 添加 Gitee 和 GitHub 双仓库地址
  - 国内用户: `https://gitee.com/hl4w/nixfiles.git`
  - 国外用户: `https://github.com/hl4w/nixfiles.git`
- **快捷键文档**: 创建 Hyprland/Niri 快捷键参考文档
  - `docs/shortcuts.md` - 中文快捷键文档
  - `docs/shortcuts_en.md` - 英文快捷键文档
- **Firefox 快捷键**: 添加 `Super+B` 打开 Firefox 浏览器
- **统一应用程序快捷键**: 统一 Hyprland 和 Niri 的应用程序快捷键配置
  - `Super+R` - 应用启动器 (Rofi)
  - `Super+Return` - 终端 (Foot)
  - `Super+E` - 文件管理器 (Nemo)
  - `Super+B` - Firefox 浏览器
  - `Super+Q` - 关闭窗口
  - `Super+C` - VSCodium
  - `Super+P` - 电源菜单 (Rofi)
  - `Super+Shift+Q` - 退出窗口管理器
- **VSCodium 支持**: 添加 VSCodium（开源版 VS Code）作为默认编辑器
  - 用户级安装 `vscodium` 包 (`home/common/apps.nix`)
  - 快捷键 `Super+C` 打开 VSCodium
- **脚本 Shebang 更新**: 将所有 sh 脚本的 shebang 从 `#!/bin/sh` 更新为 `#!/usr/bin/env bash`，确保 bash 语法正确执行
### Changed
- **许可证验证**: 确认 LICENSE 文件内容符合 GNU GPL v3.0 标准文本
- **图片查看器替换**: 将 `home/common/apps.nix` 中的 `eog`（Eye of GNOME，GTK3）替换为 `loupe`（GNOME 官方继任者，GTK4/LibAdwaita，Wayland 原生），与 evince/nemo 风格统一，支持 HEIF/AVIF/JPEG XL；同步更新 architecture、faq、migration 中英文档
- **NetworkManager 工具优化（NixOS 26.05）**：
  - 将 VPN 插件从 `home/hosts/laptop/default.nix`（用户级 `home.packages`）移至 `hosts/laptop/configuration.nix` 的 `networking.networkmanager.plugins`，因为 NM 守护进程以 root 运行，只能加载系统级插件
  - 新增 `networkmanager-openvpn`（最常见的 VPN 协议）
  - 启用 `networking.networkmanager.wifi.powersave = true`（笔记本 WiFi 省电，NixOS 官方推荐）
  - 确认 `nmcli`/`nmtui` 随 `networking.networkmanager.enable = true` 自动安装，无需单独声明
- **oh-my-rime 输入法配置框架重构**：将 oh-my-rime 从 `home.packages`（非 nixpkgs 包，会导致求值错误）改为 flake input（`github:Mintimate/oh-my-rime/main`），通过 `home.file` 将 schema/dict/lua 文件符号链接部署到 `~/.local/share/fcitx5/rime/`；用 `default.custom.yaml` 覆盖 `schema_list` 指定启用方案，让 RIME 自动生成可写的 `installation.yaml`
- **新增 Fcitx5 Catppuccin 主题**：在 `modules/input-method/default.nix` 的 `fcitx5.addons` 中添加 `catppuccin-fcitx5` 包，通过 `home.file` 写 `~/.config/fcitx5/conf/classicui.conf` 设置 `Theme=catppuccin-mocha-mauve`；支持 4 种 flavor（latte/frappe/macchiato/mocha）× 14 种 accent 配色
### Fixed
- **修复 install.sh 中 FLAKE_NAME 未加引号导致 nix 语法错误**：`scripts/install.sh` 与 `scripts/install_en.sh` 在向 `flake.nix` 的 `nixosConfigurations` 块插入主机条目时，生成的属性名未用双引号包裹（如 `my-desktop-config = mkHost "my-desktop";`）。Nix 会将含连字符的裸属性名解析为减法运算（`my - desktop - config`），导致 `nix flake check` 与 `nixos-rebuild` 失败。现已改为 `"${FLAKE_NAME}" = mkHost "${HOSTNAME}";`
- **修复 install.sh 中 sed 替换的脆弱性**：
  - 新增 `sed_escape_replacement()` 辅助函数，转义替换字符串中的 `\`、`&`、`/`，避免用户名/邮箱/主机名含元字符时破坏 sed 替换
  - Git 用户名、邮箱、flake.nix 用户名的 sed 替换改为精确字段匹配（如 `userName = "Your Name"`），并增加占位符存在性检查，实现幂等运行：重复执行时不再静默无操作，而是输出 `warn` 提示
  - 将 `sed_escape_replacement()` 定义前移至 helper 函数区，避免其在首次使用处之后才定义
- **修复 install.sh 中 flake.nix 主机条目插入逻辑**：
  - 用 `awk index()` 精确匹配 `nixosConfigurations = {` 行后插入，替代转义复杂、跨 sed 版本行为不一致的 `a \\...\\\n` 写法
  - `grep` 检测改为 `grep -qF` 固定字符串匹配，消除 4 空格 vs 6 空格的缩进不一致问题
  - 新增插入后验证步骤：插入失败时立即 `error` 终止，而非静默继续
- **修复 network.nix 中 NetworkManager DNS 选项路径错误**：`services.networkmanager.dns` 在 NixOS 中不存在，实际选项路径为 `networking.networkmanager.dns`，导致 DNS 管理设置未生效。已修正为 `networking.networkmanager.dns = "systemd-resolved"`
- **修复 input.nix 中 oh-my-rime 无法拉取及配置错误**：
  - `home.packages = [ oh-my-rime ]`：oh-my-rime 不是 nixpkgs 包，导致 Nix 求值错误
  - `fetchFromGitHub { owner = "lotem"; rev = "master"; sha256 = fakeSha256 }`：仓库实际为 `Mintimate/oh-my-rime`，默认分支为 `main`，且 `fakeSha256` 为开发占位符无法构建
  - `installation.yaml` 中 `schema_list` 引用的 `luna_pinyin_simp`、`flypy`、`bopomofo` 在 oh-my-rime 仓库中不存在（实际方案为 `rime_mint`、`rime_mint_flypy` 等）
  - `__patch` 引用的 `default.custom.yaml`、`luna_pinyin.custom.yaml`、`key_bindings.custom.yaml` 等文件在 oh-my-rime 仓库中不存在
  - 配置文件通过 `xdg.configFile."rime/..."` 写入 `~/.config/rime/`，但 fcitx5-rime 实际数据目录为 `~/.local/share/fcitx5/rime/`
## [v0.0.4] - 2026-06-15

### Added

- **脚本标准化**: 统一所有 shell 脚本的结构和风格
  - 添加一致的颜色变量 (RED, GREEN, YELLOW, NC)
  - 标准化日志函数 (`info()`, `warn()`, `error()`)
  - 添加 `confirm()` 函数支持非交互式模式
  - 添加 `usage()` 函数显示帮助信息
  - 为所有脚本添加 HL4W 品牌标识
- **update.sh 增强**: 添加主机名参数支持，可指定目标主机进行构建
- **setup-direnv.sh 增强**: 添加自动 Shell 类型检测，支持 bash/zsh/fish
- **脚本中英文同步**: 确保所有中英文脚本版本功能完全一致

### Changed

- **install.sh/install_en.sh 同步**: 更新英文版本以匹配中文版本的所有改进（主机备份、flake 验证、更新命令说明）
- **clean.sh/clean_en.sh 优化**: 更新 confirm 函数支持非交互式模式

## [v0.0.3] - 2026-06-15

### Added

- **完善 CLI 工具集**: 新增更多现代化命令行工具
  - `yazi` - 快速终端文件管理器（用 Rust 编写）
  - `dust` - 磁盘使用分析工具
  - `duf` - 磁盘空间查看工具
  - `tokei` - 代码统计工具
  - `hyperfine` - 命令性能测试工具
  - `procs` - 增强版 ps 命令
  - `zoxide` - 智能目录导航工具
- **Yazi 配置集成**: 在 `home/common/cli.nix` 中配置 Yazi 文件管理器，支持 zoxide 集成
- **Zoxide 导航**: 在 `home/common/cli.nix` 中启用 Zoxide 智能目录跳转
- **壁纸仓库说明**: 在 `wallpapers/README.md` 中添加完整壁纸集合的下载地址 `https://github.com/hl4w/wallpaper.git`
- **项目版本统一更新**: 更新所有文档文件中的版本号为 v0.0.3

### Changed

- **CLI 工具模块化**: 将 CLI 工具从 `apps.nix` 分离到独立的 `home/common/cli.nix` 模块，结构更清晰
- **shell.nix 精简**: 移除与 CLI 模块重复的配置，保持职责分离
- **文档内容更新**: 更新 README、架构文档、FAQ、迁移指南，反映最新的项目状态
- **壁纸 README 更新**: 更新 `wallpapers/README.md` 中的文件列表，仅保留实际存在的 `default.jpg`

### Fixed

- **修复 Lix 配置**: 修正 `modules/system/default.nix` 中 Lix 的引用方式，使用 `pkgs.lix` 替代 `pkgs.lixPackageSets.stable.lix`
- **修复目录结构文档**: 更新架构文档中的目录树，确保与实际文件结构一致
- **修复壁纸 README**: 修正默认壁纸文件名从 `default.png` 为 `default.jpg`

## [v0.0.2] - 2026-06-14

### Added

- **GPU 自动检测**：在 install.sh 中添加 lspci 硬件检测功能
  - 支持 NVIDIA 显卡：自动添加 `modules/hardware/nvidia.nix` 导入和内核参数
  - 支持 AMD/ATI 显卡：自动添加 `amdgpu.si_support=1` 和 `amdgpu.cik_support=1` 内核参数
  - 支持 Intel 集成显卡：自动添加 `i915.enable_psr=0` 内核参数
  - 未知显卡使用通用配置
- **英文版本支持**：为所有脚本创建英文版本
  - `scripts/install_en.sh` - 安装脚本英文版本
  - `scripts/wallpaper-watcher_en.sh` - 壁纸监听器英文版本
  - `scripts/wallpaper-color_en.sh` - 壁纸配色脚本英文版本
  - `scripts/setup-disk_en.sh` - 磁盘设置脚本英文版本
  - `scripts/clean_en.sh` - 清理脚本英文版本
  - `scripts/update_en.sh` - 更新脚本英文版本
  - `scripts/setup-direnv_en.sh` - direnv 设置脚本英文版本
- **英文文档**：创建英文版本的项目文档
  - `README_en.md` - 项目说明文档（英文）
  - `docs/CHANGELOG_EN.md` - 变更日志（英文）
  - `docs/architecture_en.md` - 架构说明（英文）
  - `docs/faq_en.md` - 常见问题（英文）
  - `docs/migration_en.md` - 迁移指南（英文）
- **开发语言 LSP 支持**：为 Go、Python、Rust、C/C++ 添加完整的语言支持（用户级配置）
  - **C/C++**: clangd、clang-tools、cmake、ninja、gdb、lldb
  - **Go**: go、gopls
  - **Python**: python3、pyright
  - **Rust**: rustc、rust-analyzer、rustfmt、cargo
- **Neovim LSP 配置**：为所有支持的语言配置了 LSP 服务器（nil_ls、clangd、gopls、pyright、rust_analyzer）

### Changed

- **NixOS 24.11+ 显卡配置更新**：将 `hardware.opengl` 替换为 `hardware.graphics`
  - `hardware-common.nix` 使用 `hardware.graphics.enable = true`
  - install.sh 安装时自动生成 GPU 通用配置
  - 简化 OpenGL 配置（`driSupport` 等选项已自动启用）
- **音频配置模块化**：将音频配置统一到 `modules/hardware/sound.nix`
  - 包含 rtkit（实时音频服务）、PipeWire（现代音频服务器）、PulseAudio 兼容性
  - `hardware-common.nix` 简化，仅保留注释引用
- **桌面配置优化**：重构 `desktop-common.nix`，分离默认值与主机特定配置
  - `modules/desktops/desktop.nix` 提供桌面选项默认值
  - `hosts/common/desktop-common.nix` 仅包含通用配置（用户组等）
  - install.sh 根据用户选择生成主机级别配置
- **文档结构优化**：将 changelog 移动到 `docs/` 目录
  - `CHANGELOG.md` → `docs/CHANGELOG.md`
  - `CHANGELOG_EN.md` → `docs/CHANGELOG_EN.md`
- **统一文档命名规范**：将英文文档命名从 `.en.md` 改为 `_en.md`
  - `README.en.md` → `README_en.md`
  - `docs/architecture.en.md` → `docs/architecture_en.md`
  - `docs/faq.en.md` → `docs/faq_en.md`
  - `docs/migration.en.md` → `docs/migration_en.md`
- **更新 README**：修复文档链接引用，从 `.zh.md` 改为 `.md`
- **更新架构文档**：完善目录结构树，添加所有实际文件：
  - `modules/boot/plymouth.nix` - Plymouth 启动动画配置
  - `modules/hardware/firmware.nix` - 额外固件支持
  - `modules/hardware/nvidia.nix` - NVIDIA 显卡驱动配置
  - `modules/hardware/sound.nix` - 音频系统配置
  - `home/common/wallpaper-watcher.nix` - 壁纸监听器用户服务
  - `secrets/example.age` 和 `secrets/README.md`
  - `wallpapers/` 目录下所有壁纸文件
- **更新项目版本号**：`flake.nix`、`README.md`、`README_en.md` 均更新为 v0.0.2
- **NixOS 26.05 兼容性优化**：更新 `breeze-icons` 包引用方式，从 `pkgs.breeze-icons` 改为 `pkgs.kdePackages.breeze-icons`，确保 KDE 包版本兼容性
- **现代化系统工具**：移除 `htop`，添加 `btop`（更现代化的系统监控）和 `fastfetch`（快速系统信息展示）到用户级配置
- **扩展字体支持**：添加 `noto-fonts-color-emoji`、`fira-code`、`source-code-pro`、`iosevka`、`font-awesome` 字体包
- **添加拼写检查器**：系统级安装 `nuspell` 引擎（比 Hunspell 快 3 倍）和英语词典（`hunspellDicts.en-us`、`hunspellDicts.en-gb-ise`）。注意：Nuspell/Hunspell 不支持中文拼写检查
- **优化 boot 配置**：
  - 移除显式的 `boot.initrd.systemd.enable`（NixOS 26.05 默认启用）
  - 添加静默启动内核参数：`quiet`、`splash`、`rd.udev.log_level=3`、`rd.systemd.show_status=auto`
  - 设置 `boot.consoleLogLevel = 3` 和 `boot.initrd.verbose = false` 减少启动日志
  - 合并 `loader.efi` 和 `loader.systemd-boot` 配置
  - 显式禁用其他引导加载器（grub、generic-extlinux-compatible）
- **使用 Lix 高性能 Nix**：将 `nix.package` 从默认的 Nix 替换为 `pkgs.lixPackageSets.stable.lix`，使用 overlay 确保依赖 Nix 的工具也使用 Lix，提升 eval 和 fetch 性能
- **Niri 使用官方库**：从 flake 输入移除 `niri`，改用 NixOS 26.05 官方库中的 `pkgs.niri`
  - 移除 `flake.nix` 中的 `niri.url = "github:YaLTeR/niri/main"`
  - 更新 `modules/desktops/niri.nix` 使用 `pkgs.niri` 而不是 `inputs.niri.packages.x86_64-linux.niri`

## [v0.0.1] - 2026-06-11

### Added

- **统一主题配置模块** (`unified-theme.nix`)
  - GTK、Qt、Hyprland、Niri、Noctalia-Shell、DMS-Shell、SDDM 共享相同的配色和图标风格
  - 主题：Adwaita-dark（深色模式）/ Adwaita（浅色模式）
  - 图标：Papirus-Dark / Papirus
  - 字体：Noto Sans CJK SC 11pt（支持中文）
  - 窗口边框：活动窗口绿色（rgba(34, 197, 94)），非活动窗口灰色（rgba(71, 85, 105)）
- **壁纸自动取色配色系统**（pywal）
  - 支持从壁纸提取颜色自动应用到终端、Shell、编辑器
  - 创建 `scripts/wallpaper-color.sh` 脚本
  - 命令别名：`wp-color`、`wp-random`、`wp-apply`、`wp-list`
- **日夜主题自动切换功能**
  - 支持根据时间自动切换深浅主题风格（6:00-18:00为白天）
  - 提供命令行工具：`theme-auto`、`theme-dark`、`theme-light`
  - 可配置日夜切换时间
- **终端模拟器**：添加 kitty 和 foot 终端（与 alacritty 并列）
- **用户级 C/C++ 语言支持**：clangd、clang-tools、cmake、ninja、gdb、lldb
- **优化 `host-template/configuration.nix`**：添加可选模块注释，使其更有效
- **Nextcloud 客户端**：在用户级添加 `nextcloud-client` 包，支持云端文件同步
- **整合 Nemo 相关包到用户级**：nemo、nemo-extensions、evince、eog 统一在 `home/common/apps.nix` 中管理
- **默认终端改为 foot**：将 Hyprland 和 Niri 的默认终端从 kitty 改为 foot（轻量级高性能终端）
- **桌面环境标识动态切换**：`unified-theme.nix` 支持根据窗口管理器自动设置 `XDG_CURRENT_DESKTOP` 环境变量
- **重构主机特定软件包配置**：将桌面/笔记本特定软件包从 `install.sh` 迁移到独立的用户级配置文件
- **分离系统级和用户级配置**：`/hosts/` 目录仅包含系统级配置，`/home/hosts/` 目录包含用户级配置，职责清晰
- **桌面配置模块** (`modules/desktops/desktop.nix`)：支持动态选择窗口管理器（hyprland/niri）、桌面 shell（dms/noctalia）和 polkit 代理（kde/hyprland），无需修改 imports
- **鼠标侧键支持**：在 Hyprland 中添加 `pass` 绑定（Button 8/9），让应用程序（如 Nemo、Firefox）能够正确处理后退/前进功能
- **更新 Qt 相关包名**：适配 NixOS 26.05 包库（`adwaita-qt` → `qt6Packages.adwaita-qt`，`qt6-multimedia` → `qt6Packages.qtmultimedia`，`fcitx5-qt` → `qt6Packages.fcitx5-qt`，`qtwayland` → `qt6Packages.qtwayland`）

### Changed

- 将 `display-manager.nix` 重命名为 `sddm.nix`，便于未来扩展其他显示管理器（如 LightDM、GDM）
- 移除 fcitx5 的 X11 支持，仅保留 Wayland 支持
- 将 `input-method.nix` 从 `hardware/` 目录移动到 `modules/` 根目录
- 移除 podman，只保留 docker（桌面端使用）
- 将 Thunar 替换为 Nemo（支持 PDF/图片预览）
- 将 Wofi 替换为 Rofi（更好的 Wayland 支持）
- 将 Exa 替换为 Eza（exa 已弃用）
- 将 LibreOffice 替换为 WPS Office CN（中国版，中文支持更好）
- **优化字体配置**
  - 创建独立的 `modules/system/fonts.nix` 模块，分离字体配置与主题配置
  - 默认字体使用英文（Noto Sans），通过 FontConfig fallback 支持中文
  - 添加 WPS Office CN 字体别名映射（宋体、黑体、微软雅黑等）
  - 安装完整中文字体：Noto CJK、思源系列、文泉驿系列
- 移除 Waybar，使用窗口管理器自带状态栏
- **优化模块结构，移除重复的包安装**
  - 合并 `unified-theme.nix` 中重复的 `environment.systemPackages` 块
  - 清理 `hyprland.nix`、`niri.nix` 中与用户级重复的包
  - 删除冗余的 `wallpaper-color.nix` 文件（内容已合并）
- **重构项目结构，按功能分类组织模块**
  - 创建 `modules/system/` 目录，存放系统基础配置
  - 创建 `modules/services/` 目录，存放网络、安全、虚拟化服务配置
  - 创建 `modules/input-method/` 目录，存放输入法配置
  - 使用 `default.nix` 作为模块入口，简化导入路径
- **改进辅助脚本功能**
  - `scripts/clean.sh`: 添加命令行参数支持，支持单独清理 store 或旧版本
  - `scripts/update.sh`: 添加根据主机名自动选择构建配置的功能
  - `scripts/setup-disk.sh`: 添加完整的命令行参数支持，支持可选加密、自定义仓库 URL、传递主机类型/窗口管理器/桌面 Shell 参数
  - `scripts/wallpaper-color.sh`: 改进 bash 检测逻辑，支持项目壁纸目录和用户壁纸目录，添加颜色输出日志函数，支持更多壁纸格式（jpg、jpeg、png、gif、webp）
- **添加壁纸文件夹**
  - 创建 `wallpapers/` 目录用于存放壁纸文件
  - 默认壁纸为中国风雄伟山河深色调（`default.jpg`）
  - 更新 `home/common/shell.nix`，自动复制壁纸目录到用户目录
  - 更新 `modules/desktops/unified-theme.nix`，添加壁纸目录自动创建支持
  - 更新 `scripts/wallpaper-color.sh`，支持从项目目录读取壁纸，添加对 Noctalia-Shell 和 DMS-Shell 的壁纸设置和配色支持
- **添加壁纸变化监听服务**
  - 创建 `scripts/wallpaper-watcher.sh` 脚本，监听壁纸变化
  - 创建 `home/common/wallpaper-watcher.nix` Home Manager 模块
  - 支持通过 Noctalia-Shell/DMS-Shell 界面选择壁纸后自动触发配色更新
- 根据 NixOS 26.05 语法检查所有 Nix 代码
- **优化鼠标侧键配置**：在 Hyprland 中添加 `pass` 绑定（Button 8/9），让应用程序（如 Nemo、Firefox）能够正确处理后退/前进功能
- **更新 Qt 相关包名**：适配 NixOS 26.05 包库（`adwaita-qt` → `qt6Packages.adwaita-qt`，`qt6-multimedia` → `qt6Packages.qtmultimedia`，`fcitx5-qt` → `qt6Packages.fcitx5-qt`）
- **创建鼠标配置模块**：`modules/hardware/mouse.nix`，记录鼠标按钮编号说明和侧键处理策略

### Fixed

- 修复 fcitx5 包名问题：`fcitx5-chinese-addons` 和 `fcitx5-configtool` 需要 `qt6Packages` 前缀
- 修复鼠标侧键 Button 8/9 未生效问题：在 Hyprland 中添加 `pass` 绑定传递事件给应用程序
- 修复 `home/common/shell.nix` 中 `exa` 命令别名，改为 `eza`
- 修复 `qtwayland` 包引用问题，需要 `kdePackages` 前缀
- 修复 `polkit-kde-agent` 包引用问题，需要 `kdePackages.polkit-kde-agent-1`
- 修复代码中 `youruser` 占位符问题
- 修复 install.sh 与 flake.nix 主机类型配置冲突问题
- **修复 `modules/system/fonts.nix` 中无效的 `fonts.fontconfig.extraFonts` 选项**：改用 `fonts.fontconfig.localConf` 添加 XML 字体别名映射，并将字体包从 `environment.systemPackages` 移到 `fonts.packages`
- **修复 `install.sh` 生成配置不完整问题**：添加 `polkitAgent` 选项支持，初始化 `POWER_MANAGEMENT` 变量避免未定义行为
- **修复 `modules/desktops/unified-theme.nix` 中重复的 `environment.systemPackages` 定义**：合并为一个 `lib.mkAfter` 块，避免 NixOS 配置合并冲突
- **修复 `home/common/dev-lsp.nix` 中无效的 `programs.language-servers` 选项**：移除不存在的 Home Manager 选项，仅保留 `home.packages`
- **修复 `home/common/input.nix` 中无效的 `programs.fcitx5` 选项**：移除不存在的 Home Manager 选项，保留 `xdg.configFile` RIME 配置
- **修复 `modules/desktops/unified-theme.nix` 中重复的 `environment.etc` 定义**：将壁纸目录和 GTK/Qt 配置文件合并到同一个 `environment.etc` 块中

### Removed

- 移除 Stylix 主题框架
- 移除 Xorg 工具（xorg.xinit、xorg.xrandr）
- 移除非必要的显示管理器（保留 SDDM）
- 移除 overlays 目录（未使用）
- 移除所有硬件配置模板文件（改为安装时自动生成）

## [2026-06-10]

### Added

- 项目初始化：基于 NixOS 26.05 的现代化配置仓库
- Hyprland 0.55.2 窗口管理器配置（通过 hyprnix 管理）
- Niri 窗口管理器配置
- DMS-Shell 轻量级桌面 Shell
- Noctalia-Shell 现代化桌面集成 Shell
- Fcitx5 + RIME 输入法配置（使用 oh-my-rime）
- GTK/Qt 主题和图标统一配置
- 交互式安装脚本（scripts/install.sh）
- SDDM 显示管理器配置（仅 Wayland 模式）
- 用户级工具配置（neovim、emacs、yazi、vlc、eza、bat）
- UEFI 引导配置（systemd-boot，保留3个开机选项）
- 模块化架构：系统配置、用户配置、硬件配置分离
- 国内镜像源配置（中科大、清华、北外镜像）加速二进制包下载
- 安装脚本支持自动生成硬件配置

### Changed

- 许可证从 MIT 变更为 GNU GPL v3.0

### Fixed

- 修复 `home/common/input.nix` 中重复的包定义问题

## [2026-06-09]

### Added

- 完成安装脚本（scripts/install.sh）开发
  - 支持输入用户名、主机名、Git 信息
  - 支持选择主机类型（Desktop/Laptop/Server）
  - 支持选择窗口管理器（Hyprland/Niri）
  - 支持选择桌面 Shell（DMS-Shell/Noctalia-Shell）
  - 自动生成主机配置和用户配置

### Changed

- 优化项目结构，模块化拆分配置文件
- 更新 flake.nix 使用 `mkHost` 函数统一管理主机配置

## [2026-06-08]

### Added

- 配置 Hyprland 使用 Lua 语法
- 添加 Niri 窗口管理器模块
- 添加 DMS-Shell 和 Noctalia-Shell 模块
- 优化主题统一配置（GTK/Qt/图标）

### Changed

- 移除 stylix 主题框架

## [2026-06-07]

### Added

- 初始化项目结构
- 添加基础系统模块（common.nix、security.nix、network.nix）
- 添加硬件模块（蓝牙、输入法）
- 添加 Home Manager 用户配置

