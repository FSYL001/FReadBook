# 交接说明（HANDOVER）

> 项目：**Fread**（仓库名 **FReadBook**；Dart 包名 `fread`；Android 包名 `com.example.fread`；Windows 可执行文件 `Fread.exe`）  
> 对外版本：**1.0.0.0**（`pubspec.yaml` 的 SemVer 仍为 `1.0.0+1`；四段版本号在 `windows/runner/Runner.rc`、`android/app/build.gradle.kts` 与 `AppConfig.version` 中显式设置）  
> 文档更新：2026-12-23；代码基线提交 `a2450e3`（本文件补全提交见 `git log -1`）  
> GitHub 仓库：<https://github.com/FSYL001/FReadBook>（Public，`master`）  
> 发布页：<https://github.com/FSYL001/FReadBook/releases/tag/v1.0.0.0>（标签 `v1.0.0.0`，已上传 APK 与 Windows 压缩包）  
> 作者：风神翼龙 / FSYL001 / 纯白蒲公英　官网：`fread.fsyl001.sbs`　作者博客：`link.fsyl001.sbs`  
> 技术栈：Flutter 3.50.4（Dart 3.14.4），Windows + Android，本地离线运行  
> 数据策略：书库、正文解析缓存、进度、笔记、设置全部保存在本机；应用没有网络访问代码，Android 未申请 INTERNET 权限

---

## 0. 一页速览

| 项目 | 当前值 |
| --- | --- |
| 软件名 / 仓库名 | Fread / FReadBook |
| 当前版本 | `1.0.0.0`（Windows FileVersion/ProductVersion、Android versionName、关于页/设定页均为此值；Android versionCode = 1） |
| 仓库地址 | <https://github.com/FSYL001/FReadBook> |
| 最新代码提交 | `a2450e3 feat: 1.0.0.0 真无缝跨章翻页、段评 SVG 气泡与 GitHub 仓库信息`（`master` 与标签 `v1.0.0.0` 指向它） |
| GitHub Release | <https://github.com/FSYL001/FReadBook/releases/tag/v1.0.0.0>，附件：`Fread-v1.0.0.0-android.apk`、`Fread-Windows-x64.zip` |
| 本地交付目录 | `dist\`（已在 `.gitignore` 排除，不入库） |
| 支持平台 | Windows 10+；Android 8.0（API 26）及以上 |
| 支持格式 | `.txt`、`.epub`（TXT 支持 UTF-8/GBK/GB18030/Big5/UTF-16 等识别） |
| Windows 数据位置 | `%APPDATA%\NovelReader\FreadBook`（历史兼容路径，**固定不可改**） |
| Android 数据位置 | 应用私有支持目录（`getApplicationSupportDirectory()`） |
| 隔离测试变量 | `FREAD_DATA_DIR`（优先）；兼容旧名 `FREADBOOK_DATA_DIR` |
| 联网情况 | 完全离线；外部链接仅交给系统浏览器/邮件等打开 |
| 自动化测试 | `flutter test --timeout 90s`：**70 个全部通过**；`flutter analyze`：`No issues found!` |
| 本轮验证 | Windows Release（真实书库副本）验证无缝滚动、SVG 段评、设置入口布局；正式数据未被修改 |
| Android 验证 | APK 构建通过并校验版本/包名/证书；**无真机或模拟器，未安装运行** |
| 最终窗口 | 已用正式数据打开 `dist\Fread-Windows-x64\Fread.exe`（书架页）；交接时 PID `53996`（进程号非永久值） |

**快速链接**

- 仓库：<https://github.com/FSYL001/FReadBook>
- Release：<https://github.com/FSYL001/FReadBook/releases/tag/v1.0.0.0>
- APK 直链：<https://github.com/FSYL001/FReadBook/releases/download/v1.0.0.0/Fread-v1.0.0.0-android.apk>
- Windows 包直链：<https://github.com/FSYL001/FReadBook/releases/download/v1.0.0.0/Fread-Windows-x64.zip>

---

## 1. 当前交付状态

### 1.1 状态表

| 项目 | 状态 |
| --- | --- |
| 核心功能（导入、书架、阅读、设置、数据备份） | 已完成并提交源码 |
| Windows Release | 已构建；真实桌面环境用“正式数据副本”验证通过（见第 7 节） |
| Android Release APK | 已构建通过；没有可用的真机/模拟器，未做实机运行验证 |
| 自动化测试 | `flutter test` 共 **70 个通过**（最终数量以实际运行为准） |
| 静态分析 | `flutter analyze`：`No issues found!` |
| Git / GitHub | `master` 已推送；标签 `v1.0.0.0`；公开 Release 已发布并上传两份构建产物 |
| 书源 / 云同步 / TTS | 仅占位页或数据结构预留，本期未实现（见第 3 节） |

### 1.2 本地交付产物（`dist/`，不纳入 Git）

| 文件/目录 | 说明 | 大小 |
| --- | --- | --- |
| `dist\Fread-Windows-x64\` | 完整 Windows Release 文件夹，入口 `Fread.exe`（整个文件夹一起分发） | 103,498,896 字节（约 98.7 MB，未压缩） |
| `dist\Fread-Windows-x64.zip` | 上述文件夹的压缩包 | 54,347,912 字节 |
| `dist\Fread-v1.0.0.0-android.apk` | Android Release 安装包（debug 证书签名） | 100,771,686 字节（约 96.1 MB） |
| `dist\README.md` | 最新用户说明 | — |
| `dist\HANDOVER.md` | 本交接文档 | — |

**SHA-256（交付校验）**

| 文件 | SHA-256 |
| --- | --- |
| `Fread-v1.0.0.0-android.apk` | `F2D8D7A7F0093CBA10B45092F9E5139BCDB363F5D2BDC7E024FDCFBB3E6F8E48` |
| `Fread-Windows-x64.zip` | `5B623FE0A5EAA3749B05A48B07108CAB4D2EF58572AF4EC234DDDB98E9F64D2F` |
| `Fread-Windows-x64\Fread.exe` | `47547FE2E2CAB47A1DF0A29458A9B6827E7A5E89F029B7186F26A4FB7F5A0061` |

> `dist/` 已写入 `.gitignore`；`build/` 也不入库。重新编译后按第 8 节脚本复制即可得到同样产物。  
> Windows 资源信息已核对：`FileVersion = 1.0.0.0`、`ProductVersion = 1.0.0.0`、`ProductName = Fread`、`FileDescription = Fread - 本地 TXT / EPUB 阅读器`、`OriginalFilename = Fread.exe`。  
> APK 已核对：`package: com.example.fread`、`versionCode = 1`、`versionName = 1.0.0.0`、`application-label = Fread`、签名 DN 为 `C=US, O=Android, CN=Android Debug`。

### 1.3 GitHub 仓库、提交、标签与 Release

- 仓库：<https://github.com/FSYL001/FReadBook>（Public，默认分支 `master`，remote `origin` 指向 `https://github.com/FSYL001/FReadBook.git`）
- 代码提交：`a2450e3`（2026-12-23，`feat: 1.0.0.0 真无缝跨章翻页、段评 SVG 气泡与 GitHub 仓库信息`）
- 标签：`v1.0.0.0` → `a2450e3`
- Release：<https://github.com/FSYL001/FReadBook/releases/tag/v1.0.0.0>
  - 标题：`Fread 1.0.0.0`
  - 发布时间：2026-12-23 01:11（本地时间，UTC 2026-12-22T17:11:26Z）
  - 附件：
    - `Fread-v1.0.0.0-android.apk`（100,771,686 字节）
    - `Fread-Windows-x64.zip`（54,347,912 字节）
  - 发布说明：见 Release 页面（由 `C:\dev\release_notes.md` 上传；内容涵盖本轮更新、下载与限制说明）
- GitHub CLI：本机 `gh` 已登录账号 `FSYL001`（scopes 含 `repo`）；提交身份仅在本仓库配置为 `FreadBook Dev <dev@freadbook.local>`。

### 1.4 本轮需求验收对照（2026-12-23）

| 用户要求 | 实现 | 验证 |
| --- | --- | --- |
| AI拆分 / 角色管理 / 朗读引擎要放在**排版设置下面**，不是排版设置里面，并且横向排列三个 | `ReaderFeatureBar` 加入阅读设置**主面板**，位于「排版设置」入口下方；`TypographyControls` 内删除这三个入口。三项用 `_FeatureChip` 等宽 `Row` 横向排列 | `test/app_flow_test.dart` 设置面板测试断言三者不存在于排版设置面板、位于主面板「排版设置」下方且 y 坐标一致、x 递增；AI拆分可点击，角色管理/朗读引擎的 `InkWell.onTap == null`；Windows 实机截图 `C:\dev\shots\t12_settings4.png` 核对 |
| 段评要用**指定 SVG 图标**，有小小角、上半部分圆形/椭圆、不是圆角矩形也不是纯圆形；数字居中 | `reader_page.dart` 中 `_commentBubbleSvg` 使用需求给定的 `<svg>`（`M20 11.5a8 8 0 0 1-8 8H5l-1.5 1.5v-5.2A8 8 0 1 1 20 11.5Z`，`fill=none`、`stroke-width=1.7`），`SvgPicture.string` 着色为 `colorScheme.primary`；数字叠在气泡主体中心（`Transform.translate(0, -0.6)`） | `test/reader_features_test.dart` 断言数字中心与气泡中心对齐（误差 ≤1px）；真实 EPUB 副本截图 + 放大图 `C:\dev\shots\t12_reader.png`、`t12_bubble_zoom.png` 核对；原 `StadiumBorder`/自绘椭圆已删除 |
| 关于页面加上 GitHub 仓库地址 | `AppConfig.github = https://github.com/FSYL001/FReadBook`；关于页「作者与链接」增加「GitHub 仓库」`SettingsTile`；`_openLink` 支持完整 `http(s)://` URL，打不开时复制完整地址 | `test/app_flow_test.dart` 关于页测试断言版本与 GitHub 文本；`AppConfig.github` 常量断言 |
| 上一章/下一章/上一张/下一张要**真无缝翻页**，不要翻过去只是进入下一章；屏幕上半部分第一章、下半部分第二章 | **滚动模式**：全书段落扁平化为一个 `ScrollablePositionedList`，删除章节尾部「继续下滑进入下一章」按钮与 overscroll 跳章；章节直接连续滚动。**分页模式**：新增 `ReaderPaginator.paginateChapters`，上一章最后一页剩余高度继续排入下一章；阅读页以章节窗口连续分页，翻页跨章不跳回下一章页首 | `test/paginator_test.dart` 断言同一页同时含两章 unit、文字不丢、页码定位；`test/app_flow_test.dart` 两条测试分别验证滚动模式同屏上下显示第一章/第二章、分页模式同页上下显示第一章末尾/第二章开头；Windows 真实 EPUB 副本滚动同屏验证（第 7.2 节） |
| 全部做完后版本 **1.0.0.0** 上传 GitHub | 版本统一为 `1.0.0.0`；Windows exe、Android APK、关于/设定显示同步；提交推送 `master`、打 tag `v1.0.0.0`、创建 Release 并上传 APK + Windows zip | exe `FileVersion/ProductVersion`、`aapt2 dump badging`、关于页测试、GitHub API/Release 查看均通过（见第 1.2、1.3 节） |

### 1.5 最终验证快照与正式数据状态

- 正式数据目录：`%APPDATA%\NovelReader\FreadBook`；本轮**未修改**正式数据（`library.json` mtime 在验证前后均为 `2026-12-22 23:57:56`）。
- 验证明细：
  - 使用隔离副本目录 `C:\dev\fb_turn12`（从正式数据复制），以 `FREAD_DATA_DIR` 指向副本运行 Release 构建；打开其中真实 4.4 MB、744 章 EPUB（旧缓存自动升级到 `parserVersion = 3`），并完成滚动跨章、段评图标、设置入口等验证。
  - 验证结束后杀掉副本进程；用 **无环境变量** 的方式启动 `dist\Fread-Windows-x64\Fread.exe`，打开正式数据书架页；截图 `C:\dev\shots\fread_final_1000_real.png`，进程存活、标题 `Fread`。
  - 正式书架显示原进度（用户当时读到第 15 章索引 / 列表显示“读到第 16 章 · 还剩 728 章”），未被验证流程改动。
- 本机验证截图（不入库，位于 `C:\dev\shots\`）：
  - `t12_reader.png`：真实 EPUB 滚动模式章界处，上半部分第 15 章末尾、下半部分第 16 章「第十四章 …」标题与正文，同时可见右侧 SVG 段评气泡；
  - `t12_bubble_zoom.png`：段评气泡放大图（SVG 描边 + 左下尖角 + 居中数字 1）；
  - `t12_settings4.png`：阅读设置主面板（窄窗口自动化时截取），显示「排版设置」下方横向排列的 AI拆分 / 角色管理 / 朗读引擎；
  - `fread_final_1000_real.png`：最终正式数据书架页。
- 注意：`C:\dev\fb_turn12`、`C:\dev\fb_turn10` 等均为验证副本，不是正式数据；后续复测请继续用隔离目录。

---

## 2. 功能完成清单

### 启动与导航

- [x] 启动即书架，底部固定「书架 / 书源 / 设定」三个标签；书源标签禁用（`enabled: false`）。
- [x] 主题模式：跟随系统 / 浅色 / 深色；5 个预设主题色 + 自定义主题色（RGB 取色盘）。
- [x] 简体中文本地化：`GlobalMaterialLocalizations.delegates`。
- [x] 全局 ESC：`Navigator.maybePop()`；阅读页 `PopScope` 接管并执行“2 秒内按 3 次返回书架”；其他页面直接返回上一级；书架多选时先退出多选。

### 书架

- [x] 自适应列数封面网格；空书架引导；底部「导入书」按钮。
- [x] 导入 `.txt` / `.epub`，可多选；导入中显示进度。
- [x] 重复书提示（覆盖/取消）；EPUB 无目录时询问「智能识别 / 保持原样 / 取消导入」。
- [x] TXT 编码识别（UTF-8、GB18030/GBK、Big5、UTF-16 有/无 BOM 启发式）。
- [x] 多选模式：置顶/取消置顶、移动分组、删除（二次确认）；**多选状态下系统返回键 / ESC 只退出多选**。
- [x] 单书「⋯」菜单：书籍详情、分组、标签、删除；详情面板可改分组/标签。
- [x] 自定义分组：分组筛选 chips、分组管理页；「全部」中分组显示为文件夹卡片（2×2 组内前 4 本封面，空组保持空白，文件夹图标在右上角），进入 `GroupShelfPage`。
- [x] 置顶标记、封面、进度文案（未开始 / 读到第 x 章 · 还剩 y 章）。
- [x] TXT 长按封面可更换封面（JPG/PNG/WEBP/BMP）。
- [x] 书籍排序：置顶优先，其后按最近阅读/添加时间（详见 `LibraryService`）。

### 阅读页

- [x] 自动恢复上次章节与字符偏移；EPUB 优先用保存的 CFI 定位，失效时回退章节 + 偏移。
- [x] 三种翻页方式：**滚动**（默认）、**无动画分页**、**平移分页**。
  - **滚动模式真无缝**：全书所有章节段落合并为一个 `ScrollablePositionedList`，章节间没有断点/按钮；同一屏可同时显示上一章末尾与下一章开头。
  - **分页模式真无缝**：`ReaderPaginator.paginateChapters` 跨章节连续排版；同一页可同时包含上一章末尾与下一章开头；前后翻页自然跨章。
  - 分页模式支持：左右 30% 点击翻页、中间呼出菜单、左右滑动、上下滑动、鼠标滚轮；滚动模式点击内容呼出菜单，滚轮/触控板/触屏正常滚动。
- [x] 顶部菜单：返回、书名、当前章节名、搜索；底部菜单：上一章、进度条（点按/拖动按全书进度跳转）、下一章、目录 / 书签 / 深色(浅色) / 设置；底部页脚进度百分比与时间/电量。
- [x] 菜单 5 秒无操作自动隐藏；设置面板打开时暂停自动隐藏。
- [x] 目录面板：分卷/章层级、当前章高亮、点击跳转、自动滚到当前章。
- [x] 本书内搜索：按章节分组、命中淡红高亮、章节标题与上下文、点击结果跳转定位。
- [x] 书签/笔记/段评面板：添加当前页书签、删除（有确认）、点击跳转；无内容时提示长按选字。
- [x] EPUB 书内超链接：目录链接、跨文档链接、同文档 `#fragment` 锚点、脚注/尾注；解析为 `InlineRun.linkChapter/linkOffset`。
- [x] 外部链接（http/https/mailto/tel）：点击由系统浏览器/邮件/电话应用打开（`url_launcher`）。
- [x] 选字：`SelectionArea` + `Text.rich`，支持跨段连续选择；选字菜单为横向圆角 `TextSelectionToolbar`，按钮：复制 / 分享 / 笔记（单段选区多一个「段评」）；桌面端右键呼出；`SelectionMenuRegistry.extraActions` 预留扩展。
- [x] 段评：
  - 只有选区完整位于同一段才显示「段评」；
  - 点击后弹「写段评」对话框，保存到 `Book.paragraphComments`；
  - 已有段评的段落右侧显示**需求指定 SVG 描边对话气泡**与数量（数字居中，超过 99 显示 `99+`），点击打开段评面板，可查看、继续发表、删除；
  - 滚动与分页模式共用右侧 28px 留白栏；分页测量同步收窄；跨章页中按 unit 所属章节索引匹配段评；
  - 备份导出/合并且包含段评（按 id 去重）。
- [x] 笔记编辑弹窗（标题/正文），保存到书库；备份同步。
- [x] 阅读计时：仅前台且当前路由时累计；退出/切后台/失焦保存；总时长与每本时长同步累计。

#### 阅读设置（阅读页底部「设置」）

- [x] **字号**：A− / A+ 即时调整。
- [x] **字体**：中文字体（思源宋体、思源黑体、霞鹜文楷）、英文字体（Literata、Inter）与系统字体；带预览、选中勾、许可弹窗。
- [x] **背景**：6 个预设背景 + 自定义背景（HSV 色盘、色相条、RGB 滑杆、10 个收藏色位、保存）；支持浅/深切换整个应用主题（深色主背景 `#262626`）。
- [x] **翻页方式**：滚动 / 无动画 / 平移。
- [x] **排版设置入口**：点入后只包含排版控制——行距预设/滑杆、段距滑杆、页边距预设/自定义。
- [x] **主面板「排版设置」入口下方横向三个入口**（`ReaderFeatureBar`，不属于排版设置内部）：
  - **AI拆分**：可点击进入 AI 拆分设置栏；开关 `value=false` 且 `onChanged=null`（默认关闭且不可打开）；「关闭（暂未开放）」；API Key 输入框 `enabled=false`；角色管理、朗读引擎灰色不可用。
  - **角色管理**：灰色占位，不可点。
  - **朗读引擎**：灰色占位，不可点。
  - AI 拆分面板的返回按钮回到设置主面板（不是排版设置）。
- [x] 设置即时生效并持久化到 `settings.json`（`SettingsService` 串行写队列）。

### 设定

- [x] 个人信息栏：可更换头像（`file_picker`，限制格式/大小）。
- [x] 个人资料卡：右上角「⋮」→「编辑资料」，可编辑昵称与个人简介；默认简介「在文字里，遇见更大的世界。」；去掉“点击头像可更换”提示（头像仍可点）。
- [x] 主题模式、主题色（预设 + 自定义取色器）。
- [x] 阅读偏好页（复用阅读设置控件，可恢复默认阅读设置）。
- [x] 存储信息页（数据根目录可复制、占用明细、自动备份说明）。
- [x] 语言页（仅简体中文）。
- [x] 数据管理：导出 JSON、导入 JSON、恢复最近自动备份、清空全部数据（两次确认；清空前自动备份且保留自动备份）。
- [x] 关于页：应用图标、名称、标语、`版本 1.0.0.0 · 支持 Windows 与 Android`；作者与链接（作者、官网、作者博客、**GitHub 仓库**，点击系统浏览器打开，失败复制地址）；应用信息（名称/格式/平台/离线）；开源字体许可弹窗；隐私说明。
- [x] 云同步占位页；书源占位页。

### 数据与备份

- [x] `library.json` / `settings.json` JSON 原子写入；`LocalStore` 临时文件 + 替换。
- [x] 阅读进度 800ms 防抖；退出/切后台/销毁前 flush（`dispose` 用 `scheduleMicrotask` 延迟落库）。
- [x] 自动备份：导入数据、恢复、清空数据前生成；保留最近 5 份（`backups/auto_*.json`）。
- [x] 备份内容：书籍信息、阅读进度（含 `currentCfi`）、阅读设置、主题、书签、笔记、段评、分组、阅读时长、待恢复记录。
- [x] 导入备份匹配：书名+作者一致（TXT 额外要求字数一致）；匹配后恢复进度并合并书签/笔记/段评；未匹配写入 `pendingRestores`，导入同书后自动恢复；导入前自动备份。
- [x] 备份不含书籍文件本体/封面/头像；恢复设置时不覆盖头像；旧备份标记 `freadbook-backup` 兼容读取。
- [x] 导出的手动备份文件名为 `Fread备份_<时间戳>.json`；格式标记 `fread-backup`，`formatVersion = 1`，`appVersion = 1.0.0.0`。

### 资源与工程

- [x] 内置字体与许可：`NotoSerifSC`、`NotoSansSC`、`LXGWWenKai`、`Literata`、`Inter`（SIL OFL 1.1），`assets/fonts/licenses/`。
- [x] 应用图标：`assets/icon/app_icon.png`；Android mipmap 与 Windows `windows/runner/resources/app_icon.ico`（`tool/gen_icons.py` 生成）。
- [x] Windows：窗口标题「Fread」；ProductName「Fread」、FileDescription「Fread - 本地 TXT / EPUB 阅读器」、OriginalFilename `Fread.exe`、FileVersion/ProductVersion `1.0.0.0`。
- [x] Android：应用名「Fread」、包名 `com.example.fread`、`minSdk=26`、`versionName=1.0.0.0`、`versionCode=1`、MainActivity `com.example.fread.MainActivity`。
- [x] 品牌与链接：`AppConfig` 集中管理名称、作者、官网、作者博客、GitHub、版本、扩展名、备份版本、窗口尺寸。
- [x] 环境变量：`FREAD_DATA_DIR`（兼容 `FREADBOOK_DATA_DIR`）可覆盖数据根目录（`lib/main.dart`）。
- [x] 文档与示例：`README.md`、`HANDOVER.md`、`samples/` 三本示例（UTF-8 TXT、GBK TXT、EPUB）。
- [x] 字体、图标、示例生成脚本位于 `tool/`。

---

## 3. 未完成 / 预留功能

### 3.1 书源

- 书架底部「书源」标签禁用；`lib/screens/booksource/book_source_page.dart` 为空状态占位页。
- 当前没有网络访问代码，也没有网络相关权限。
- 后续接入建议：
  1. 新增 `BookSource` 模型与解析接口，支持搜索/详情/目录/正文四步抓取；
  2. 新建 `BookSourceService`（网络请求、缓存、并发限制、编码识别、UA 与超时）；
  3. 在 `Book` 中增加来源字段，扩展导入/书架支持“在线书”；
  4. 增加书源管理页与搜索页；阅读页复用现有章节结构。

### 3.2 云同步

- `lib/screens/settings/cloud_sync_page.dart` 为占位页，只提示数据都在本机，建议用数据管理迁移。
- 无账号体系、后端接口或密钥存储。后续可先做“手动导出到网盘/文件夹”的半自动方案。

### 3.3 TTS（语音朗读）

- 已预留：
  - `lib/models/tts_models.dart`：`TtsEngineKind`、`TtsPlaybackState`、`TtsVoice`、`TtsSynthesisConfig`、`SpeechSentence`、`ChapterSpeechScript`（句子偏移、说话人、音色映射、`speakerVoiceMap`）。
  - `lib/services/tts/tts_provider.dart`：`TtsProvider` 抽象、`TtsPlaybackEvent`、`OnlineTtsProvider`/`LocalTtsProvider` 扩展点、`TtsController` 骨架（`attachProvider`、`setConfig`、`loadScript`）。
  - 阅读设置主面板的「排版设置」入口下方已有横向「朗读引擎」灰色占位入口（不可点击）；尚无实际朗读/正在朗读状态。
- 接入步骤建议：
  1. 实现具体 `TtsProvider`：
     - **本地**：Android 用系统 `TextToSpeech`（如 `flutter_tts`）；Windows 用 SAPI/OneCore（或自带离线引擎，注意语音包许可）。
     - **在线**：实现 `initialize`、`listVoices`、`updateConfig`、`speak`、`speakScript`、`pause/resume/stop`；密钥只存本机（`SettingsService`/安全存储），**不要写入导出的备份 JSON**。
  2. 实现 `TtsController` 的 `play/pause/resume/stop/nextSentence`：按 `ChapterSpeechScript.sentences` 顺序推进，通过 `speech.speakerId` → `speakerVoiceMap` → `voiceId` 切换音色（`ChapterSpeechScript.resolveVoice` 已提供辅助）。
  3. 章节生成脚本：`Chapter.plainText` 按句号/问号/叹号/换行切分，记录 `startOffset/endOffset`；说话人识别可先留空，后续接 AI/规则标注并填充 `speakerVoiceMap`。
  4. 阅读页接入“听书”按钮，播放时高亮当前 `SpeechSentence`，翻页/退出时暂停或停止；`AppLifecycleState.paused` 时停止/暂停并保存进度。
  5. 数据模型完整；导入/导出暂不包含朗读状态。

### 3.4 其它未做项

- **语言**：仅简体中文，界面字符串为硬编码中文；新增语言需接入 `intl`/ARB 本地化。
- **导入字体**：字体面板提示“暂不支持导入字体”，只可选系统字体与内置开源字体。
- **文件关联**：Windows 未注册 `.txt/.epub` 文件关联，也未做“打开方式”传参；只能应用内导入。
- **Windows 单实例**：未限制多开（多开同时写同一数据目录有风险，建议只开一个）。
- **安装包/签名**：Windows 为绿色文件夹/zip，无 MSI 安装程序与代码签名；Android 使用调试证书（见第 9 节）。
- **AI 拆分 / 角色管理 / 朗读引擎**：仅入口与占位数据，未接入实际 API/模型/语音。
- **搜索范围**：本书内搜索；没有跨书搜索。

---

## 4. 数据存储

### 4.1 数据根目录

| 平台 | 位置 |
| --- | --- |
| Windows | `%APPDATA%\NovelReader\FreadBook`（`AppServices._defaultDataRoot()` 中**显式固定**） |
| Android | `getApplicationSupportDirectory()`，即应用私有目录（包名 `com.example.fread`） |
| 测试/开发 | 环境变量 `FREAD_DATA_DIR` 覆盖根目录（`lib/main.dart`，兼容旧名 `FREADBOOK_DATA_DIR`） |

> Windows 数据目录仍固定为 `%APPDATA%\NovelReader\FreadBook`：路径里的 `NovelReader` 是历史兼容名称，显示名已统一为 Fread，但代码刻意固定同一路径。**不要改动 `_defaultDataRoot()` 的 Windows 分支**，否则旧数据会“消失”（文件仍在磁盘，应用读不到）。  
> 升级、重装、删除程序目录都不会影响数据；换电脑复制整个 `FreadBook` 文件夹即可。  
> Android 卸载应用会清空应用私有数据；卸载前先在「设定 → 数据管理」导出备份。

### 4.2 目录内容

```
<root>/
├─ library.json                    书库、进度、书签、笔记、段评、分组、阅读时长、待恢复记录
├─ settings.json                   主题、阅读设置、头像路径、自定义背景色位
├─ files/<bookId>.<ext>            导入的原始文件副本（TXT/EPUB）
├─ books/<bookId>/chapters.json    解析后的章节与富文本内容（含 parserVersion）
├─ books/<bookId>/images/          EPUB 内嵌图片/SVG（以及回退封面等）
├─ covers/<bookId>.<ext>           封面（自动生成或用户更换）
├─ avatars/avatar.<ext>            头像
└─ backups/
   ├─ auto_yyyyMMdd_HHmmss_SSS.json  自动备份（最多保留 5 份，文件名时间降序清理）
   └─ latest.txt                     最近自动备份指针
```

> 手动导出的 JSON 由文件选择器写入用户选择的位置，默认文件名 `Fread备份_<时间戳>.json`。

### 4.3 关键 JSON 字段

**`library.json`**

- `version`: 1
- `totalReadingSeconds`: 累计阅读秒数
- `groups`: `[{id, name, createdAt}]`
- `pendingRestores`: `[{...}]` 未匹配备份的待恢复记录
- `books`: `Book.toJson()` 列表，关键字段：`id/title/author/description/type/filePath/contentFilePath/coverPath/fileHash/encoding/totalChapters/wordCount/groupId/pinned/onShelf/smartSplit/addedAt/lastReadAt/currentChapter/currentOffset/currentCfi/currentChapterProgress/readingSeconds/tags/bookmarks/notes/paragraphComments`

**`settings.json`**

- `app`: `AppSettings.toJson()`（主题模式/主题色/昵称/简介/头像等）
- `reader`: `ReaderSettings.toJson()`（字体、字号、行距、段距、页边距、背景色/自定义背景色位、翻页方式等）

**`books/<bookId>/chapters.json`**

- `BookContent.toJson()`：`parserVersion`、`chapters`（`title/volumeTitle/blocks` 等）
- 正文块 `ContentBlock` 包含 `kind`、`runs`、标题/列表 level、对齐/背景/边框/圆角/边距等 CSS 盒字段；
- 行内 `InlineRun` 包含文本/图片、粗斜体、下划线/删除线/颜色/背景/边框/圆角、链接（`linkChapter/linkOffset` 或 `linkHref`）与 CFI 来源（`sourceCfi/sourceOffset`）等；
- `BookContent.currentParserVersion = 3`；旧 EPUB 缓存（`parserVersion < 3`）在 `LibraryService.loadContent()` 打开时重新解析，章节数量和标题序列一致才替换。

**备份 JSON**

- `format`: `fread-backup`（兼容读取 `freadbook-backup`）
- `formatVersion`: 1
- `app`: `Fread`；`appVersion`: 当前 `AppConfig.version`（`1.0.0.0`）
- `exportedAt`、`note`、`settings`、`stats`、`groups`、`books`（含进度 `currentCfi`）、`pendingRestores`

### 4.4 数据安全与隔离验证约定

1. **验证/复测必须使用隔离副本目录**，避免污染正式书库：
   ```powershell
   Copy-Item "$env:APPDATA\NovelReader\FreadBook" 'C:\dev\fb_copy' -Recurse -Force
   $env:FREAD_DATA_DIR = 'C:\dev\fb_copy'
   & 'build\windows\x64\runner\Release\Fread.exe'
   ```
   `FREAD_DATA_DIR` 只对当前 PowerShell 进程及其子进程生效，**不要用 `setx`** 改系统环境变量。
2. 自动化点击/截图前先关闭所有其它 Fread/旧 NovelReader 窗口，避免按屏幕坐标误点旧窗口并写入正式数据。历史教训：曾因后台旧窗口误触导致进度变动，后从已知快照恢复；正式数据恢复前务必先备份。
3. 正式窗口最终验证时，确认当前 shell **没有** `FREAD_DATA_DIR`/`FREADBOOK_DATA_DIR`，打开 `dist\Fread-Windows-x64\Fread.exe`，仅停留在书架，不要打开书。
4. 如需修改正式数据（极不推荐），先复制 `library.json`/`settings.json`/相关章节缓存，并记录 mtime 与字段快照。

### 4.5 备份与恢复规则

- 自动备份触发：导入 JSON、恢复备份、清空数据前；最多保留 `AppConfig.autoBackupKeepCount = 5` 份。
- 恢复匹配键：书名 + 作者（TXT 还要求字数一致）；匹配后恢复进度/设置与合并书签笔记段评；未匹配的写入 `pendingRestores`，后续导入同书自动恢复。
- 恢复设置不会覆盖头像；备份不包含书籍正文/封面/头像文件，跨设备需重新导入原书。
- 导入前会自动再做一份自动备份；清空全部数据需连续两次确认。

---

## 5. 代码结构与模块职责

### 5.1 目录树（`lib/` 全量）

```
lib/
├─ main.dart                       入口：读取 FREAD_DATA_DIR，AppServices.bootstrap，运行 ReadingApp
├─ app.dart                        MaterialApp、主题、Provider、全局 ESC 快捷键
├─ core/
│  ├─ app_config.dart              名称/作者/链接/版本/扩展名/备份版本/最大宽度/窗口尺寸
│  ├─ design.dart                  颜色、字体、圆角、间距 tokens 与明暗 ThemeData
│  ├─ epub/
│  │  ├─ epub_css.dart             CSS 解析、选择器、层叠、单位/颜色、@import/@media/盒子样式
│  │  ├─ epub_html_reader.dart     HTML5/XHTML DOM → ContentBlock（语义、CSS 盒子、链接、SVG、ruby 等）
│  │  └─ epub_cfi.dart             EPUBCFI 解析/生成、范围/断言/侧偏、位置 ↔ CFI
│  ├─ parsers/
│  │  ├─ txt_parser.dart           TXT 编码识别、章节/分卷/开篇切分、无章节兜底
│  │  └─ epub_parser.dart          OCF/ZIP、OPF、NAV/NCX、spine/fallback、CSS 资源、SVG 图片/封面、链接解析
│  ├─ reader/
│  │  ├─ reader_typography.dart    正文排版样式、CSS 盒子/行内盒子、段落间距/缩进辅助
│  │  ├─ paginator.dart            分页测量：单章 paginate + 跨章 paginateChapters
│  │  └─ book_search.dart          章节全文搜索与命中片段
│  └─ utils/
│     ├─ format.dart               时间/百分比/文件大小等格式化
│     ├─ ids.dart                  书籍/书签/笔记/段评等 ID 生成
│     └─ image_dimensions.dart     图片尺寸解析（分页用）
├─ models/
│  ├─ chapter.dart                 InlineRun / ContentBlock / Chapter / BookContent（parserVersion=3）
│  ├─ book.dart                    Book / Bookmark / Note / ParagraphComment / BookGroup
│  ├─ reading_settings.dart        字体目录、背景预设、行距/段距/页边距、ReaderSettings
│  ├─ app_settings.dart            主题模式/主题色、AppSettings
│  ├─ backup.dart                  Backup/PendingRestore 等备份模型
│  └─ tts_models.dart              TTS 预留数据结构
├─ services/
│  ├─ app_services.dart            bootstrap 与默认数据根目录（Windows 固定路径）
│  ├─ app_paths.dart               数据目录结构与文件相对路径
│  ├─ local_store.dart             本地 JSON/字节读写、原子写入、临时文件替换
│  ├─ settings_service.dart        设置读写与串行保存队列
│  ├─ library_service.dart         书库、进度、书签、笔记、段评、分组、阅读时长、内容缓存/升级
│  ├─ import_service.dart          TXT/EPUB 解析为 BookContent、图片落盘、EPUB 图片尺寸回填
│  ├─ backup_service.dart          导出/导入/自动备份/恢复/清空
│  └─ tts/tts_provider.dart        TTS 抽象与 Controller 骨架
├─ screens/
│  ├─ home_shell.dart              底部导航（书架/书源/设定）
│  ├─ bookshelf/
│  │  ├─ bookshelf_page.dart       书架网格、多选、导入、菜单、分组筛选
│  │  ├─ book_cover.dart           封面（含 SVG/占位）
│  │  ├─ book_detail_sheet.dart    书籍详情/分组/标签
│  │  ├─ group_pages.dart          分组管理/移动分组
│  │  └─ group_shelf_page.dart     分组书单页
│  ├─ booksource/book_source_page.dart  书源占位页
│  ├─ reader/
│  │  ├─ reader_page.dart          阅读页：滚动/分页、菜单、选字、段评、链接、CFI、进度、设置浮层
│  │  ├─ reader_settings_panel.dart 阅读设置主面板与各子面板（字体/背景/排版/AI拆分）
│  │  ├─ reader_settings_widgets.dart 字号、背景、翻页、排版控件、ReaderFeatureBar、功能芯片
│  │  ├─ reader_widgets.dart       阅读页共用小组件
│  │  ├─ reader_inline_box_text.dart 行内 CSS 背景/边框自绘（不拆选区）
│  │  ├─ catalog_sheet.dart        目录面板
│  │  ├─ search_page.dart          本书内搜索
│  │  ├─ bookmark_note_sheet.dart  书签/笔记面板与编辑弹窗
│  │  └─ paragraph_comments_sheet.dart 段评面板/写段评
│  └─ settings/
│     ├─ settings_page.dart        设定页
│     ├─ theme_color_page.dart     主题色
│     ├─ reader_preferences_page.dart 阅读偏好
│     ├─ storage_page.dart         存储信息
│     ├─ data_page.dart            数据管理
│     ├─ language_page.dart        语言（简体中文）
│     ├─ cloud_sync_page.dart      云同步占位
│     └─ about_page.dart           关于页（品牌、链接、GitHub、版本、字体许可）
└─ widgets/
   ├─ common.dart                  通用页框架、SettingsGroup/SettingsTile、对话框、Snackbar、空状态
   └─ color_picker.dart            HSV/RGB 取色器
```

### 5.2 核心数据流与架构说明

1. **启动**：`main.dart` 解析 `FREAD_DATA_DIR` → `AppServices.bootstrap(dataRoot)` → 创建 `AppPaths`、`LocalStore`、`SettingsService`、`LibraryService`、`BackupService` 等 → 读取 `settings.json`、`library.json`、应用主题 → `ReadingApp`（Provider 注入）。
2. **导入**：`ImportService` 读取文件字节 → TXT（`TxtParser`）或 EPUB（`EpubParser`，含 CSS/HTML/CFI）→ 生成 `BookContent` → 写入 `books/<id>/chapters.json`、图片/封面/原文件副本 → `LibraryService` 写 `library.json`。
3. **打开阅读**：`LibraryService.loadContent(book)` 读取章节缓存；EPUB 旧 `parserVersion` 自动用原文件重解析并替换（章节数+标题一致才替换）；阅读页用保存的 `currentCfi`（EPUB）优先定位，否则 `currentChapter + currentOffset`。
4. **滚动模式**：`_loadBook` / `_goToChapter` 构建 `_scrollItems`（全局段落列表）与全局下标；`_buildScrollContent` 用一个 `ScrollablePositionedList.builder` 渲染全部章节；`_onScrollPositions` 把顶部可见 unit 映射回章节/偏移，更新进度与 CFI；程序化跳转用 `_pendingScrollTarget` + post-frame `jumpTo` + 位置锁。
5. **分页模式**：`ReaderPaginator.paginateChapters` 对一个章节窗口 `[start, end)` 连续分页；阅读页根据当前章节锚定窗口（默认包含上一章与后续若干章），滚动/翻页接近边界时自动扩展窗口；`_applyPagedPosition` 用 `PagedPage.startChapterIndex/startCharOffset` 更新当前章节、偏移与进度。
6. **内容渲染**：`ReaderTypography.buildSpanForSlice` 将 `ContentBlock/InlineRun` + CSS 样式转成 `TextSpan`，块级 CSS 由 `_wrapBlockCss` 包裹，行内 CSS 盒子由 `ReaderInlineBoxText` 自绘，确保分页测量与渲染使用同一套样式。
7. **段评/笔记/书签**：均绑定 `chapterIndex + charOffset`（段评另存 `paragraphText`），由 `LibraryService` 管理并在备份中包含。
8. **版本**：`AppConfig.version` 控制显示；Windows/Android 原生版本在各自工程中显式写 `1.0.0.0`，请勿只改一处。

### 5.3 主要依赖（`pubspec.yaml`）

| 依赖 | 约束 | 用途 |
| --- | --- | --- |
| `material_ui` | `^1.1.0` | 本环境 Material 组件库（不要 import `flutter/material.dart`） |
| `provider` | `^6.1.6` | 状态注入（SettingsService/LibraryService 等） |
| `path_provider` / `path` | `^2.1.7` / `^1.9.1` | 应用数据目录与路径拼接 |
| `file_picker` | `^13.6.3` | 导入 TXT/EPUB、头像/封面选图、导出位置 |
| `archive` / `xml` / `html` | `^4.7.1` / `^7.2.0` / `^0.15.8` | EPUB ZIP/OPF/XML 与 HTML5 解析 |
| `scrollable_positioned_list` | `^0.3.8` | 滚动模式连续定位列表 |
| `share_plus` | `^13.3.1` | 选字分享 |
| `battery_plus` | `^7.1.2` | Android 状态栏电量 |
| `package_info_plus` | `^10.2.2` | 应用信息（预留/读取） |
| `url_launcher` | `^6.3.2` | 官网/博客/GitHub/外部链接打开 |
| `flutter_svg` | `^2.3.0`（lock 解析为 2.6.0） | SVG 图片/封面/段评图标渲染 |
| `chinese_codec` | `^0.1.4` | GBK/GB18030/Big5 解码 |
| `crypto` | `^3.0.8` | 文件哈希/内容校验（导入去重等） |
| `cupertino_icons` | `^1.0.8` | 图标依赖 |
| dev: `flutter_test` / `flutter_lints` | SDK / `^6.0.0` | 测试与静态分析 |

### 5.4 平台工程与品牌/版本

- **Windows**（`windows/`）：
  - 窗口标题 `Fread`（`windows/runner/main.cpp`，Unicode 转义保持 ASCII 源）；
  - `CMakeLists.txt`：`BINARY_NAME "fread"`，`project(fread ...)`；
  - `Runner.rc`：ProductName/OriginalFilename/FileDescription 为 Fread；版本号固定 `VERSION_AS_NUMBER 1,0,0,0`、`VERSION_AS_STRING "1.0.0.0"`；
  - 注意：**不要给 `flutter build windows` 传 `--build-name=1.0.0.0`**：Flutter 3.50 会把四段 SemVer 解析失败并退回 `1.0.0`，反而覆盖资源版本。版本由 `Runner.rc` 固定即可。
- **Android**（`android/`）：
  - `namespace` / `applicationId`：`com.example.fread`；
  - `MainActivity.kt` 位于 `android/app/src/main/kotlin/com/example/fread/MainActivity.kt`；
  - `AndroidManifest.xml`：`android:label="Fread"`；无 INTERNET 权限；
  - `android/app/build.gradle.kts`：`minSdk = 26`，`versionCode = flutter.versionCode`（pubspec `+1` → 1），`versionName = "1.0.0.0"`（显式字符串），release 使用 debug 签名配置（模板）；
  - **重要**：此文件必须保持 UTF-8 **无 BOM**，且维持现有插件块不要随意加 Kotlin 插件行；此前给该文件写入 BOM 曾导致 Gradle 的 Kotlin/插件解析报错。需要改文件时用无 BOM 的编辑器/patch 工具，完成后跑 `flutter build apk --release` 验证。
  - 工具版本：JDK 17、Android SDK API 36、build-tools 36.0.0、NDK 28.2.13676358、CMake 3.22.1（见 README）。
- **品牌兼容**：旧环境变量 `FREADBOOK_DATA_DIR`、旧备份格式标记 `freadbook-backup`、旧 Windows 数据目录 `%APPDATA%\NovelReader\FreadBook` 均保留兼容；旧 `.idea` 的 iml 本地重命名不入库。

---

## 6. 关键实现注意事项（改动前请先读）

1. **不要用 `flutter/material.dart`**：本环境 Material 组件来自 `package:material_ui/material_ui.dart`；主题、按钮、Icons 等都用它。本地化通过 `GlobalMaterialLocalizations.delegates`。
2. **滚动模式定位与 PageStorage**：`ScrollablePositionedList` 会通过 `PageStorage` 恢复旧位置；`_ReaderScrollScope` 为每次跳转提供独立 `PageStorageBucket`（`PageStorageKey('reader-scroll-$_scrollResetCounter')`）。**不要再把 `chapterIndex` 放进列表 Key/Scope**，否则滚动跨章时整表重建、位置丢失；章节跳转通过递增 `_scrollResetCounter` 触发新作用域即可。
3. **滚动模式程序化跳转**：`initialScrollIndex` 在长列表/变高条目下可能偏移，且靠近书末/内容不足一屏会被最大滚动范围回弹。因此统一用 `_pendingScrollTarget` → post-frame `_scrollController.jumpTo(index, alignment: 0)` 精确对齐，并用 `_ignoreScrollPositionUpdates` 锁住 `_onScrollPositions`；用户触摸（`_onPointerDown`）、滚轮（`_onPointerSignal`）或主动滚动（`UserScrollNotification`/带 dragDetails 的 `ScrollUpdateNotification`）时解锁。锁定期结束后若顶部仍是全局第 0 项且当前目标章节仍在视口内（书太短），保持当前章节，避免把 CFI/搜索定位结果误判成第一章。
4. **滚动模式进度**：不要再恢复 `_scrollAtBottom` 强制“最后一章末尾/进度 1”的旧逻辑（内容不足一屏时会把 CFI/搜索打开的结果直接改掉）。进度始终按视口顶部 unit 所在章节/偏移计算。
5. **分页连续分页**：`PageUnit.chapterIndex`、`PagedPage.startChapterIndex` 是跨章基础；`paginate` 内部委托 `paginateChapters([chapter])`，旧测试语义保持。阅读页的 `_pagedWindowStart/_pagedWindowEnd` 为章节窗口；`_paginationKey` 只包含窗口范围和设置/尺寸，不包含 `_chapterIndex`，否则每跨一章都会重建分页。窗口边界由 `_extendPagedWindow`/`_extendPagedWindowNearEdge` 扩展；`_turnPage` 在目标越界时扩展窗口并通过 `_pendingPageTurn` + post-frame 重试。
6. **分页页内章节归属**：页面渲染、选字、笔记、段评、链接、评论目标、`_applyPagedPosition` 一律使用 `unit.chapterIndex` / `page.startChapterIndex`，不要用 `_chapterIndex` 代替。`_selectionChapterCandidates()` 会按当前页 unit 章节（分页）或当前视口 items（滚动）给出候选章节。
7. **翻页测量与渲染共用样式**：`ReaderPaginator` 与 `_buildSelectableText` 必须使用同一份 `reader_typography.dart` 样式；否则分页边界会裁行/留白。分页宽度为 `pageWidth - _commentRailWidth`（28px 段评栏），改动栏宽必须同步分页测量。
8. **dispose 期间不能 notifyListeners**：阅读页销毁时最后一次进度/时长保存放入 `scheduleMicrotask`；改回同步 `_saveProgress()` 可能触发 `setState() called when widget tree was locked`。
9. **阅读页不能使用 `pumpAndSettle`**：时钟/计时器每秒触发帧；widget 测试应定量 `pump(Duration)`；真实文件 I/O 用 `tester.runAsync`（见 `test/app_flow_test.dart`）。
10. **数据目录**：见第 4.1 节；Windows 不要改 `_defaultDataRoot()`。
11. **设置/进度落盘**：`SettingsService` 保存是串行队列；`LibraryService` 进度 800ms 防抖，退出阅读/切后台/导出/清空等前调用 `flush()`。阅读页退出最多等 flush 800ms，剩余写入在后台队列继续完成。
12. **书签/笔记/段评偏移**：绑定章节 index + `charOffset`（段评另存原文）；修改解析逻辑要保持 `plainText` 偏移映射稳定，否则旧数据会错位。
13. **字体资源**：`pubspec.yaml` 声明 5 个字体文件及许可目录；新增字体要同步字体目录常量、字体面板、许可文件与 README。
14. **图标**：界面图标主要来自 Material Icons；应用图标由 `assets/icon/app_icon.png` 经 `tool/gen_icons.py` 生成 Android mipmap 与 Windows `app_icon.ico`。
15. **示例文件**：修改示例生成逻辑后执行 `dart run tool/gen_samples.dart` 重新生成 `samples/`。
16. **选字与段评**：正文用 `SelectionArea` 包住 `Text.rich`，不要改回每段独立 `SelectableText`；菜单由 `SelectionArea.contextMenuBuilder` 返回 `TextSelectionToolbar`，不要返回裸 `Material`（会被 Overlay 拉满整屏）。菜单按钮必须使用弹出时捕获的 `_selectionText`。`_singleBlockForSelection()` 决定是否显示段评；跨段选区不得显示段评。段评数量刷新依赖 build 中对 `paragraphComments.length` 的 `context.select` 订阅。
17. **段评图标（指定 SVG）**：`_commentBubbleSvg` 是需求原文指定的 SVG；用 `SvgPicture.string` + `colorFilter(primary)` 绘制 28×28 描边气泡，数字用 `Transform.translate(0, -0.6)` 居中叠在主体中心。不要改回 `StadiumBorder`、圆角矩形、纯圆形或旧的自绘椭圆。
18. **EPUB 链接与 CFI**：`InlineRun.linkChapter/linkOffset` 为解析后的书内链接，`linkHref` 为外部链接；`sourceCfi/sourceOffset` 记录 DOM 来源；`BookContent.parserVersion` 当前为 3，`LibraryService.loadContent()` 才做旧缓存升级。`EpubCfiLocator.cfiForPosition/locate` 用于保存/恢复；备份包含 `currentCfi`。
19. **阅读页输入按键**：`_onPointerDown` 只接受主按键（`(e.buttons & kPrimaryButton) != 0`）；右键/中键留给文字选择与菜单，避免与翻页/阅读菜单同时触发导致框架断言/灰块。
20. **深色色号**：深色主背景统一 `#262626`（`ReaderSettings.darkBackgroundColor`）；旧 `#1E1E1E` 在读取设置时迁移；`SettingsService.toggleReaderDark()` 同时切换阅读背景与整个 App `themeMode`。
21. **版本号 1.0.0.0**：`pubspec.yaml` 的 `version` 只能是三段 SemVer（当前 `1.0.0+1`，用于 `versionCode=1`）；对外四段版本在四处同步：`AppConfig.version`、`windows/runner/Runner.rc`、`android/app/build.gradle.kts`（`versionName`）、`dist` APK 文件名/README/HANDOVER/Release。`flutter build windows` 不要传四段 `--build-name`。
22. **设置入口布局**：AI拆分/角色管理/朗读引擎是 `ReaderFeatureBar`，只在阅读设置**主面板**的「排版设置」入口下方横向显示；不要放回 `TypographyControls` 内部。角色管理/朗读引擎必须保持灰色且 `InkWell.onTap == null`；AI拆分面板返回主面板。
23. **关于页链接**：`AppConfig.github` 是完整 URL（`https://github.com/FSYL001/FReadBook`）；`_openLink` 兼容有无 scheme 的地址；打不开时把完整 URL 复制到剪贴板并提示。
24. **Git / 发布**：源码推送 `origin master` 与标签 `v1.0.0.0`；`dist/`、`build/`、`.dart_tool/`、`.idea/`、`*.iml`、`.flutter-plugins-dependencies` 不入库；发布附件用 `gh release upload` 或 `gh release create` 上传 `dist` 产物。不要随意替换核心依赖或加入联网代码，保持离线定位。

---

## 7. 测试与验证记录

### 7.1 自动化测试（最终结果）

- 命令：`. C:\dev\env.ps1` → `flutter analyze` → `flutter test --timeout 90s`
- `flutter analyze`：**No issues found!**
- `flutter test`：**70 个全部通过**（2026-12-23 最终运行，耗时约 9 秒）

| 测试文件 | 数量 | 覆盖内容 |
| --- | --- | --- |
| `test/txt_parser_test.dart` | 12 | UTF-8/GBK/GB18030/Big5/UTF-16（有无 BOM）、卷/章/开篇识别、句子里的“第一章”不误切、无标题兜底、CRLF/空白、空正文、空文件报错、Chapter 偏移映射 |
| `test/epub_parser_test.dart` | 11 | 元数据、NAV/NCX 目录与嵌套/锚点、语义与图片、忽略脚本/CSS 不破坏正文、无目录智能切分、错误文件、图片尺寸回填、SVG 封面/插图 |
| `test/epub_standards_test.dart` | 14 | CSS 选择器/层叠/@import/媒体/`!important`/颜色、盒子、按边边框（a 下划线、标题下边框）、`list-style:none`、行内/块级盒子、外部链接、内部链接与 ruby/表格/SVG 降级、CFI 路径与断言、CFI 解析/范围/转义/侧偏、位置↔CFI、EPUB CFI 来源往返 |
| `test/backup_test.dart` | 4 | 导出字段与不含正文/文件、跨设备匹配恢复、待恢复记录、无效备份报错、自动备份与清空恢复 |
| `test/book_search_test.dart` | 4 | 命中与高亮偏移、英文大小写、长段落截断、maxHits |
| `test/paginator_test.dart` | 4 | 分页测量/文字与图片完整/页码定位、超长段落切片、空章节、**跨章节连续分页（同页混合两章、文本不丢、页码定位）** |
| `test/app_flow_test.dart` | 11 | 书架→阅读→菜单自动隐藏→3 次返回；分页翻页与进度；设置面板（含 AI 入口位置/横向/禁用状态/AI 面板/返回）；本书内搜索跳转；自定义背景；滚动连续跨章同屏；分页跨章来回；多页章节边界翻回；滚动上滚上一章；分页同样边界同屏；关于页版本与 GitHub |
| `test/reader_features_test.dart` | 8 | EPUB 链接解析；CFI 优先定位并写回；选字菜单+写段评；目录链接跳章/锚点；跨段选择不显示段评；**段评 SVG 气泡数量与数字居中**；阅读页深/浅主题；资料卡编辑 |
| `test/shelf_folder_test.dart` | 2 | 分组文件夹 2×2 卡片与进入；书架多选返回/ESC 只退出多选 |
| `test/helpers/test_epub.dart` | — | 测试用 EPUB fixture 构造（支持 PNG/SVG、NAV/NCX、链接等） |

**`test/app_flow_test.dart` 11 个用例名称（当前代码顺序）**

1. 书架→阅读→菜单自动隐藏→2秒内3次返回才退出
2. 分页模式：无动画/平移均可翻页且进度随之前进
3. 阅读设置面板：分页方式、字号、字体、排版与即时持久化
4. 本书内搜索：按章节展示结果，点击结果跳转到对应章节
5. 自定义背景：保存到收藏色位并点击应用
6. 滚动模式：章节连续衔接，同一屏上下同时显示第一章与第二章
7. 分页模式：点击、上下滑动、滚轮都能跨章来回无缝翻页
8. 分页模式：多页章节从第一章末页翻到第二章，再翻回第一章末页
9. 滚动模式：章节开头继续向上滚动可看到上一章末尾
10. 分页模式：章节边界同一页上下同时显示第一章末尾与第二章开头
11. 关于页显示 1.0.0.0 版本与 GitHub 仓库地址

**`test/reader_features_test.dart` 8 个用例名称**

1. EPUB 书内链接解析为章节索引与锚点偏移
2. EPUB 打开时优先按已保存的 CFI 定位，并继续写回 CFI
3. 选字菜单是小长条工具栏，并可写段评
4. 点击书内目录链接跳到对应章节和锚点位置
5. 跨段选择不显示段评，单段选区才显示段评
6. 有段评的段落显示评论气泡和数量，点开可查看并继续评论
7. 阅读页深色/浅色切换整个应用主题，深色使用 #262626
8. 设定页资料卡可编辑昵称与个人简介

> 测试数量演进：首版 38 → 2026-12-22 中段 50 → 2026-12-22 交付 67 → 2026-12-23 **70**。新增：跨章节连续分页（1）、分页同屏跨章（1）、关于页版本/GitHub（1）；滚动连续衔接由改写原滚动跨章测试覆盖；气泡居中/设置入口位置断言并入既有测试。

### 7.2 Windows 实机验证（真实 Release）

**2026-12-23（本轮，1.0.0.0）**

- 构建：`flutter build windows --release`（未传四段 `--build-name`）→ `build\windows\x64\runner\Release\Fread.exe`，资源版本核对 `FileVersion = ProductVersion = 1.0.0.0`。
- 隔离副本：从正式数据复制到 `C:\dev\fb_turn12`，通过 `FREAD_DATA_DIR` 指向副本启动 Release 构建；正式数据 `library.json` 的 mtime 保持 `2026-12-22 23:57:56` 不变。
- 真实 EPUB 验证：打开 4.4MB、744 章《无职转生：魅魔剑神？我不认！》，旧缓存由 `parserVersion 2` 自动升级到 `3`。
  - 滚动模式：视口顶部显示第 15 章末尾「【鲁迪乌斯：倒计时：77:38:47】」段落，紧接着同一屏下方显示第 16 章「第十四章 保罗绝对是你可以托付终身的人！」标题与正文；页面底部不再有「继续下滑进入下一章」按钮/断点（截图 `t12_reader.png`）。
  - 段评：真实书库中该段已有 1 条段评；右侧显示指定 SVG 描边气泡（左下小尖角、圆形主体）且数字 `1` 居中；放大核对 `t12_bubble_zoom.png`。
  - 阅读设置主面板：`AI拆分 / 角色管理 / 朗读引擎` 在「排版设置」下方横向排列；AI拆分带主题色描边/图标可用，角色管理、朗读引擎灰色禁用（截图 `t12_settings4.png`，自动化时窗口较窄但布局完整）。
- 正式数据窗口：全部副本进程关闭后，以无 `FREAD_DATA_DIR`/`FREADBOOK_DATA_DIR` 环境变量启动 `dist\Fread-Windows-x64\Fread.exe`，正常显示正式书架、标题 `Fread`，未打开书、未写数据（截图 `fread_final_1000_real.png`）。
- 本机截图在 `C:\dev\shots\`（不入库）；隔离数据在 `C:\dev\fb_turn12`、`C:\dev\fb_turn10` 等；不要当成正式书库。

**2026-12-22 及之前的 Windows 实测（历史）**

- 使用系统文件选择框导入 TXT（含 106 万字、445 章 GB18030 大文件，编码识别/正文/章节正常）；导入 EPUB 示例《星海拾遗》（3 章，分卷/粗体/斜体/引用/图片）。
- 书架显示、自适应列数、置顶、分组 chips、进度文案、底部导航；打开阅读恢复位置；目录/分卷/当前章高亮/点击跳转；修复章节顶部裁切。
- 菜单出现与 5 秒自动隐藏；ESC 一次提示“再按 2 次返回书架”，2 秒内连续 3 次返回；其他页面 ESC 返回。
- 阅读设置：A+ 即时重排、切换霞鹜文楷、米黄背景、自定义背景保存色位；排版滑杆即时生效并写入 `settings.json`；进度/阅读时长落盘。
- 旧版真机副本验证：选字/右键/阅读菜单叠加时旧 `SelectableText` 实现的 ErrorWidget 灰块问题；改为 `SelectionArea` 后反复操作无异常；EPUB 书内 CSS/链接与旧缓存升级通过。
- 已修复的真实问题记录：章节跳转顶部裁切（PageStorage 隔离）；目录面板高度收缩；自定义背景保存时 Snackbar 遮挡色位（改为内联提示）；Serious 灰块（ErrorWidget）；段评/选字菜单误触发。

### 7.3 Android

- `flutter build apk --release` 成功：`versionName = 1.0.0.0`、`versionCode = 1`、包名 `com.example.fread`、应用名 `Fread`、debug 证书；APK 大小约 96.1MB。
- `aapt2 dump badging` 与 `apksigner verify --print-certs` 已核对（输出见第 1.2 节）。
- **无 Android 真机/模拟器**（`flutter devices`/`adb devices` 无设备，avdmanager 无 AVD），因此安装、触控、输入法、文件选择器、通知栏、系统返回手势、分享、真机字体度量等未实机验证。
- 上架前必须换正式签名（当前 `release` 使用 debug 签名配置）。

### 7.4 未验证/受限范围

- Android 实机全部交互（见 7.3）。
- Windows 鼠标拖选工具栏、跨段选字、右键菜单在 2026-12-22 已实际验证；本轮未重复逐个拖选，但相关测试仍通过。
- 分页“平移/无动画”的真实动画观感与真实触屏手势：由 widget 测试覆盖逻辑，未逐帧录屏核对。
- 搜索页实际输入/高亮、书签/笔记面板的实际增删：功能由 widget 测试覆盖，未做完整鼠标自动化。
- 关于页/字体许可弹窗/云同步占位页等的最终视觉以 App 实际打开为准；关于页文本由 widget 测试断言。
- 真实 EPUB 滚动模式在书末/短书场景下的全局跳转已由算法锁与测试覆盖，未逐一验证所有章节位置的 CFI 跳转。

---

## 8. 重新编译 / 运行 / 打包 / 发布

### 8.1 当前机器工具位置

- Flutter：`C:\dev\flutter`（Flutter 3.50.4 / Dart 3.14.4）
- JDK 17：`C:\dev\jdk17`
- Android SDK：`C:\dev\android-sdk`（API 36、build-tools 36.0.0、NDK 28.2.13676358、CMake 3.22.1）
- 环境脚本：`C:\dev\env.ps1`（设置 `JAVA_HOME`、`ANDROID_HOME`、`ANDROID_SDK_ROOT`、`FLUTTER_ROOT`、PATH）
- 仓库：`C:\Users\JKH\Desktop\GIT\0Amyhub\FreadBook`
- 本机辅助脚本/目录（不在仓库内）：`C:\dev\click_top.ps1`、`C:\dev\shot.ps1`、`C:\dev\wheel.ps1`、`C:\dev\env.ps1`、`C:\dev\shots\`、`C:\dev\release_notes.md`、验证副本目录等。

### 8.2 常用命令

```powershell
. C:\dev\env.ps1
Set-Location 'C:\Users\JKH\Desktop\GIT\0Amyhub\FreadBook'

flutter pub get                    # 拉取依赖
flutter analyze                    # 静态检查；应为 No issues found!
flutter test --timeout 90s         # 全量测试；应为 70 个全部通过

flutter run -d windows             # 调试运行（可选 -d emulator/设备）
flutter build windows --release    # 产物：build\windows\x64\runner\Release\Fread.exe
flutter build apk --release        # 产物：build\app\outputs\flutter-apk\app-release.apk
```

> 不要对全量 `lib/` 直接跑 `dart format`：此前一次 `dart format lib` 造成 50+ 文件格式噪声并引入 curly-braces lint；仓库现有代码并非整体 dartfmt 风格，改动请按文件局部用 `apply_patch`，确需格式化时只针对小片段并立即 `flutter analyze`。

### 8.3 版本号机制（重要）

| 位置 | 当前值 | 说明 |
| --- | --- | --- |
| `lib/core/app_config.dart` `AppConfig.version` | `1.0.0.0` | 关于页/设定页显示、备份 `appVersion` |
| `windows/runner/Runner.rc` | `VERSION_AS_NUMBER 1,0,0,0` / `VERSION_AS_STRING "1.0.0.0"` | exe 文件/产品版本 |
| `android/app/build.gradle.kts` | `versionName = "1.0.0.0"` | APK versionName；`versionCode = flutter.versionCode`（1） |
| `pubspec.yaml` | `version: 1.0.0+1` | 仅用于 Pub SemVer 与 versionCode；四段 `1.0.0.0` 不是合法 Pub SemVer |
| 产物命名 | `dist\Fread-v1.0.0.0-android.apk` | README/HANDOVER/Release 同步 |

- **Windows 不要传 `--build-name=1.0.0.0`**（Flutter 警告 `could not parse version 1.0.0.0+1, defaulting to 1.0.0` 且会把资源版本改回 1.0.0）；直接 `flutter build windows --release`，由 `Runner.rc` 固定 1.0.0.0。
- 改版本时同步 5 处、重编双端、验证 exe `VersionInfo` 与 APK `aapt2 dump badging`，再更新 dist/README/Release。

### 8.4 打包到 `dist/`

```powershell
Set-Location 'C:\Users\JKH\Desktop\GIT\0Amyhub\FreadBook'
$dist = 'dist'
$winDir = Join-Path $dist 'Fread-Windows-x64'
foreach ($p in @($winDir, (Join-Path $dist 'Fread-Windows-x64.zip'),
                 (Join-Path $dist 'Fread-v1.0.0.0-android.apk'),
                 (Join-Path $dist 'Fread-v1.0.0-android.apk'))) {
  if (Test-Path $p) { Remove-Item $p -Recurse -Force }
}
Copy-Item 'build\windows\x64\runner\Release' $winDir -Recurse
Compress-Archive -Path $winDir -DestinationPath (Join-Path $dist 'Fread-Windows-x64.zip') -Force
Copy-Item 'build\app\outputs\flutter-apk\app-release.apk' (Join-Path $dist 'Fread-v1.0.0.0-android.apk') -Force
Copy-Item 'README.md' (Join-Path $dist 'README.md') -Force
Copy-Item 'HANDOVER.md' (Join-Path $dist 'HANDOVER.md') -Force
```

校验：

```powershell
Get-Item 'dist\Fread-Windows-x64\Fread.exe' | ForEach-Object { $_.VersionInfo | Format-List FileVersion,ProductVersion,FileDescription,ProductName }
& 'C:\dev\android-sdk\build-tools\36.0.0\aapt2.exe' dump badging 'dist\Fread-v1.0.0.0-android.apk' |
  Select-String '^package:|^application-label'
& 'C:\dev\android-sdk\build-tools\36.0.0\apksigner.bat' verify --print-certs 'dist\Fread-v1.0.0.0-android.apk'
Get-FileHash 'dist\Fread-v1.0.0.0-android.apk','dist\Fread-Windows-x64.zip' -Algorithm SHA256
```

### 8.5 GitHub 发布流程

```powershell
Set-Location 'C:\Users\JKH\Desktop\GIT\0Amyhub\FreadBook'
git status --short                    # 应干净
git add -A
git commit -m "docs: 详细更新交接文档"
git push origin master
git tag -f v1.0.0.0 <目标提交>
# 首次推送标签直接 push；若已有同名标签需移动，用 git push --force origin v1.0.0.0
git push origin v1.0.0.0
gh release create v1.0.0.0 'dist\Fread-v1.0.0.0-android.apk' 'dist\Fread-Windows-x64.zip' `
  --title 'Fread 1.0.0.0' --notes-file 'C:\dev\release_notes.md' --latest
# 已有 Release 仅更新附件/说明时：
# gh release upload v1.0.0.0 'dist\Fread-v1.0.0.0-android.apk' --clobber
# gh release edit v1.0.0.0 --notes-file 'C:\dev\release_notes.md'
```

- 远端：`origin = https://github.com/FSYL001/FReadBook.git`；默认分支 `master`；gh 登录账号 `FSYL001`（`repo` scope）。
- 当前状态：`master` 与 `v1.0.0.0` 指向代码提交 `a2450e3`；Release `v1.0.0.0` 已发布并有两个附件（APK/zip）；后续文档提交会推进 `master`，标签/Release 仍指向 `a2450e3`（如需把文档绑定进同一 tag，需重新打 tag 并更新 Release，通常仅代码变化才重打）。
- `dist` 里的 README/HANDOVER 不会自动出现在 GitHub Release；仓库内文档随 `master` 更新。若需让 Release 附件也包含文档，可另上传或更新 Release 说明。

### 8.6 隔离测试数据目录与运行

```powershell
# 1) 复制正式数据到隔离目录（不要反过来）
Copy-Item "$env:APPDATA\NovelReader\FreadBook" 'C:\dev\fb_copy' -Recurse -Force
# 2) 仅对当前进程设置数据目录并启动
$env:FREAD_DATA_DIR = 'C:\dev\fb_copy'
& 'C:\Users\JKH\Desktop\GIT\0Amyhub\FreadBook\dist\Fread-Windows-x64\Fread.exe'
# 3) 验证完成后关闭进程；如要启动正式数据，新开 PowerShell 且不要设置该变量
```

- 兼容变量：`FREADBOOK_DATA_DIR` 在 `FREAD_DATA_DIR` 未设置时生效。
- 不设置时：Windows 读取 `%APPDATA%\NovelReader\FreadBook`。
- 正式数据最终启动必须确认 `$env:FREAD_DATA_DIR` 为空且没有其它后台 Fread 窗口。

---

## 9. 已知问题与限制

1. **Android 未实机验证**：仅构建与静态校验通过；触摸、输入法、系统文件选择器、通知栏/电池、系统返回手势、分享、真机字体分页等未验证。建议交接后先用真机跑核心流程。
2. **Android 发布签名**：release 使用模板 debug 签名，可自装但不可上架；正式发布前生成 keystore 并配置 `signingConfigs.release`。
3. **分页排版跨平台差异**：分页高度依赖字体度量；同一本书 Windows/Android 每页字数可能不同，属正常现象。
4. **EPUB 支持边界**：支持无 DRM 的标准 EPUB2/EPUB3、嵌套目录/分卷、书内文档与锚点链接、外部 http/https/mailto/tel、图片/SVG 图片、ruby、表格语义、常用 CSS 选择器/层叠/盒子样式与行内美化、EPUBCFI 解析/生成/定位；**不支持**复杂布局（flex/grid/float/固定定位）、伪元素生成内容、`@font-face` 下载字体、媒体覆盖（SMIL）、脚本、音视频、DRM；复杂内容会退化为线性排版或无法打开。
5. **TXT 编码识别**：按 BOM 与字节启发式判断，罕见/混合编码可能识别错误；可先转 UTF-8 再导入。
6. **目录与章节**：TXT 按正则/规则识别卷章，异常标题可能识别不理想；EPUB 无目录可用“智能识别”；TXT 无章节时按约 3000 字兜底分段。
7. **备份局限**：备份 JSON 不含正文/封面/头像文件；恢复设置不覆盖头像；自动备份仅本机最近 5 份；待恢复记录依赖后续导入同书。
8. **Windows 打包**：无安装程序、无代码签名、未限制单实例；首次运行可能弹 SmartScreen；多开写同一数据目录有风险。
9. **字体导入**：不支持导入自定义字体；仅系统字体 + 3 中文 + 2 英文内置字体。
10. **语言**：仅简体中文，硬编码字符串；多语言需接入本地化框架。
11. **书源 / 云同步 / TTS**：未实现，仅入口占位/数据模型预留（第 3 节）。
12. **无文件关联**：不能双击 TXT/EPUB 用本应用打开，需书架内导入。
13. **测试注意**：ReaderPage 使用周期计时器，禁止 `pumpAndSettle`；真实 I/O 需 `tester.runAsync`，否则挂起/超时。
14. **旧 EPUB 缓存升级**：只有新解析的章节数量与标题序列完全一致才替换；差异较大时保留旧缓存，需重新导入获得新 CSS/CFI/链接能力。
15. **段评定位**：绑定章节 + 段落偏移 + 原文；重新分章/换文件后旧段评可能偏移；备份只按段评 id 去重合并。
16. **滚动模式近书末跳转**：`ScrollablePositionedList` 在剩余内容不足一屏时会回弹到最大滚动范围，目标章节可能无法贴顶；代码以进度锁保持目标章节/进度，用户实际滚动后再按顶部重新计算。这是当前交互取舍，不是可保证“任意位置都贴顶”。
17. **滚动模式内存/首屏**：一次构建全书 `_scrollItems`（每段一条记录）并懒渲染；当前 4.4MB/744 章 EPUB 验证正常。若未来支持超大文件（数十万段），需关注 `_scrollItems` 和初始 `jumpTo` 开销，可改为分段窗口加载。
18. **分页窗口与跳转**：分页按 `[当前章-1, 当前章+若干]` 窗口连续排版；顺序翻页稳定，但跳转到远处章节会用新窗口重新分页，章节起点的页边界可能变化（属正常重排）；靠近窗口末页会提前扩展窗口。
19. **相邻章同页时的“当前章节”**：进度、CFI、菜单章节标题以**页面起始位置所在章节**为准；一页混合两章时顶部菜单显示起始章，页底可能已进入下一章。这是连续翻页的预期行为。
20. **段评气泡固定尺寸**：SVG 28×28、文本 9.5/6.8px、`99+` 截断；如改主题色/字号/DPI 极大值，需目测检查居中与是否超出 28px 栏。
21. **`flutter_svg` 体积/运行**：SVG 封面/插图/段评图标由 `flutter_svg` 渲染；当前 APK 约 96 MB，SVG 解析在运行时进行，极端复杂 SVG 可能降级/缺图。
22. **旧 Windows 自动化/正式数据风险**：桌面坐标点击可能命中后台旧窗口；验证务必隔离数据并关闭旧窗口（详见第 12 节）。
23. **`dist`/Release 与源码同步**：GitHub Release 附件是打包时快照；后续仅改文档/源码不会自动更新 APK/zip，需要重新构建、上传。

---

## 10. Git 提交记录与仓库状态

- 仓库：`origin https://github.com/FSYL001/FReadBook.git`（Public）
- 本地仓库身份（仅本仓库）：`FreadBook Dev <dev@freadbook.local>`
- 忽略项：`build/`、`dist/`、`.dart_tool/`、`.idea/`、`*.iml`、`.flutter-plugins-dependencies`、`samples/*.tmp` 等（见 `.gitignore`）
- 当前提交历史（`git log --oneline --reverse`，按时间）：

| # | 提交 | 说明 |
| --- | --- | --- |
| 1 | `f8ea19c` | chore: 初始化 Flutter 工程与 Windows/Android 平台配置 |
| 2 | `06441a9` | feat(core): 主题设计、数据模型、本地存储与书库服务 |
| 3 | `0fda8b6` | feat(parser): 实现 TXT/EPUB 解析、分页与全文搜索 |
| 4 | `01274a2` | feat(reader): 实现阅读页、目录搜索、书签笔记与选字菜单 |
| 5 | `f9de2ae` | feat(bookshelf): 实现书架网格、导入流程、详情与分组 |
| 6 | `908e3a5` | feat(settings): 实现设定、主题、阅读偏好与数据管理 |
| 7 | `aa3f8b3` | test: 补充解析、备份、分页、搜索与界面流程测试 |
| 8 | `08e2ebc` | docs: 补充 README、HANDOVER、示例文件与生成脚本 |
| 9 | `2785734` | feat: 完善 EPUB 书内链接与阅读体验（段评、分组文件夹、Fread 风月品牌） |
| 10 | `53f7903` | docs: 更新 Fread 风月品牌、功能说明与测试记录 |
| 11 | `9ac47d2` | fix: 修复选字与段评、灰块、全局深浅色和分页跨章连续翻页 |
| 12 | `8963134` | feat: 重命名 Fread、完善 EPUB CSS/HTML/SVG/CFI 与阅读设置入口 |
| 13 | `a2450e3` | feat: 1.0.0.0 真无缝跨章翻页、段评 SVG 气泡与 GitHub 仓库信息（**当前 `v1.0.0.0` 标签与 Release 指向**） |
| 14 | 本次文档提交（见 `git log -1`） | docs: 详细补全交接文档与验收记录 |

- 远端状态（2026-12-23）：`refs/heads/master` 已包含上述 1–13 及本次 docs 提交（以 `git ls-remote origin refs/heads/master` / `git log -1` 为准）；`refs/tags/v1.0.0.0` 指向 `a2450e3`；Release `v1.0.0.0` 已发布。
- 说明：如果推送文档提交后要看最新 `master`，`git ls-remote origin refs/heads/master` 与 `git log -1` 核对；若需要给最新文档也打 tag，需另行决定（当前 Release 附件与 tag 均基于 `a2450e3` 构建版本，未因文档更新重建）。

---

## 11. 交接快速验收清单（下一任维护者）

按顺序执行，每步记录结果；全部通过即环境可用：

1. **环境与源码**
   - [ ] `. C:\dev\env.ps1`；`flutter --version` 为 3.50.x/Dart 3.14.x；`flutter pub get` 成功。
   - [ ] `flutter analyze` → `No issues found!`。
   - [ ] `flutter test --timeout 90s` → `All tests passed!`，共 70 个。
   - [ ] `git status` 干净；`git remote -v` 指向 `FSYL001/FReadBook`；`git log -1` 最新为本次文档提交；`git ls-remote origin refs/tags/v1.0.0.0` 存在。
2. **GitHub / Release**
   - [ ] 打开 <https://github.com/FSYL001/FReadBook> 可访问，`master` 含 `a2450e3` 及文档提交。
   - [ ] 打开 <https://github.com/FSYL001/FReadBook/releases/tag/v1.0.0.0> 可见 APK 与 Windows zip 两个附件，大小与第 1.2 节一致。
3. **版本校验**
   - [ ] `dist\Fread-Windows-x64\Fread.exe` 的 `FileVersion/ProductVersion` 为 `1.0.0.0`。
   - [ ] `aapt2 dump badging dist\Fread-v1.0.0.0-android.apk` 显示 `com.example.fread`、`versionCode=1`、`versionName=1.0.0.0`、`application-label:'Fread'`。
   - [ ] 关于页显示 `版本 1.0.0.0 · 支持 Windows 与 Android`，并有「GitHub 仓库」项。
4. **功能冒烟（建议用隔离副本数据，不要动正式数据）**
   - [ ] 启动后停在书架，标题 `Fread`；导入/打开书；目录、搜索、书签、笔记、段评可用。
   - [ ] 阅读设置主面板：「排版设置」**下方**横向为 AI拆分 / 角色管理 / 朗读引擎；点 AI拆分进入设置栏（开关关闭不可开、API Key/角色/朗读灰）；返回回到主面板；进入排版设置后只有行距/段距/页边距。
   - [ ] 段评气泡为描边 SVG（左下小尖角、圆形主体），数字居中；点击打开段评面板。
   - [ ] 滚动模式：滚到章节交界，一屏上下同时看到上一章末尾与下一章开头；没有「继续下滑进入下一章」。
   - [ ] 分页模式（设置切到无动画/平移）：翻到章节边界时同一页含上一章末尾与下一章开头；再翻回上一页正常。
   - [ ] 打开 EPUB：目录链接/外部链接可点；关闭重开后按 CFI/章节位置恢复。
   - [ ] 返回键/ESC：阅读页 2 秒内 3 次退出；书架多选下只退出多选。
   - [ ] 备份导出/导入（含进度、书签、笔记、段评、设置）与自动备份恢复。
5. **发布/文档**
   - [ ] 修改代码后重新构建 Windows/Android；核对版本、更新 `dist`（README/HANDOVER 同步）；必要时重新打 tag/Release 并上传附件。
   - [ ] 正式数据只做最终书架打开验证；确认 `%APPDATA%\NovelReader\FreadBook\library.json` 未被意外改动。

---

## 12. 常见故障排查与机器注意事项

### 12.1 构建与版本

- **`flutter build windows` 报 version 警告或 exe 版本不是 1.0.0.0**：检查是否误传 `--build-name=1.0.0.0`；去掉参数，确认 `windows/runner/Runner.rc` 的宏为 `1,0,0,0` / `"1.0.0.0"`，重新 build。
- **Android Gradle/Kotlin 报插件/`kotlin {}` 错误**：先确认 `android/app/build.gradle.kts` 没有 UTF-8 BOM（应无 `EF BB BF` 开头），且插件块保持现有状态；此前 BOM 会触发此错误。
- **Windows build 目录异常**：一般不需要删除 `build/windows`；若 CMake 缓存因依赖变化报错，可 `flutter clean` 后重建（会延长构建时间）。`build/`、`dist/` 均不入库。
- **`flutter analyze` 出现 curly_braces 等 lint**：可能是对整仓库运行了 `dart format`；只对改动片段格式化并补大括号。
- **Android SDK/NDK 路径**：必须通过 `C:\dev\env.ps1` 设置环境；`flutter doctor` 可核对。
- **git push/gh 报错**：`gh auth status` 应为 `FSYL001`；网络失败重试；Release 已存在时用 `gh release upload --clobber` / `gh release edit` 而非再次 `create`。

### 12.2 测试

- `flutter test` 卡住/超时：检查测试是否漏了 `tester.runAsync`（真实文件/图片 I/O）或对 ReaderPage 用了 `pumpAndSettle`；统一用 `pump(Duration)` + `pumpFrames` 辅助。
- 测试找不到文本：检查 ReaderPage 是否处于正确的滚动/分页模式（默认滚动）；分页相关测试先 `services.settings.updateReader(... pageTurnMode: PageTurnMode.slide/none)`。
- 测试清理：每个 widget 测试用 `tempDir` 并在 tearDown 删除；真实数据目录不受测试影响。

### 12.3 实机/UI 自动化

- 桌面截图/点击脚本（`C:\dev\shot.ps1`、`click_top.ps1`、`wheel.ps1`）按物理像素 + 窗口相对坐标工作；DPI 1.75 下窗口物理约 2065×1435。
- **菜单 5 秒自动隐藏**：打开菜单和点击「设置」必须在同一次脚本中快速完成（例如 `<1s`）；分两次命令会因超时先隐藏菜单，点击落到正文/他处，出现“点了没反应/页面滚动”的假象。本轮最终成功截图前就是在同一脚本里先点中间再点设置。
- 其它窗口（旧 NovelReader、DSH、远程桌面等）可能抢焦点/遮挡；先结束所有 `Fread`/旧版进程，用 `click_top` 置前，最好先 `shot` 确认当前窗口。
- 窗口可能被远程桌面/自动化改变尺寸；以实际 `shot` 输出尺寸为准，坐标按截图重新换算，不要假定固定 2065×1435。
- 不要对正式数据做菜单/设置/翻页试错；使用 `FREAD_DATA_DIR` 副本。若需截图段评/设置，副本里同样保留正式书库内容（复制后再操作）。
- 结束副本进程后再启动正式窗口；验证正式窗口只用 `dist\Fread-Windows-x64\Fread.exe`，不要用副本环境变量。
- 截图证据存放在 `C:\dev\shots\`；`read_image` 可放大核对（或 Pillow 裁剪）；本轮截图已列在第 1.5 节。

### 12.4 数据与故障

- 书库“消失”：确认是否被 `FREAD_DATA_DIR` 指到别处；Windows 正式目录必须是 `%APPDATA%\NovelReader\FreadBook`；不要改 `_defaultDataRoot()` 或随意迁移。
- 旧 EPUB 无新样式/链接/CFI：检查 `books/<id>/chapters.json` 的 `parserVersion`；差异太大时重新导入 EPUB。
- 备份恢复“没有反应”：检查备份的 `format` 是否为 `fread-backup`/`freadbook-backup`，并与当前书名+作者（TXT 还核对字数）匹配；未匹配会出现在待恢复记录。
- 段评数量/位置不刷新：检查 build 中 `context.select` 对 `paragraphComments.length` 的订阅与 `_commentTargets` 章节+段落 key。
- Release 中纯灰块：历史上是 Flutter `ErrorWidget`（构建断言）；现已改用 `SelectionArea` 等修复，若复现优先查选区/菜单/布局断言，不要误判为背景色问题。

---

**交接结论**：核心功能、EPUB 标准适配、真无缝跨章（滚动 + 分页）、段评 SVG 图标、设置入口布局、关于页 GitHub、1.0.0.0 版本与 GitHub Release 均已完成并验证；当前唯一明确的未实机项是 Android 真机运行与正式签名，另见第 3/9 节的计划功能与限制。
