# 交接说明（HANDOVER）

> 项目：Fread（代码包名 `fread`；Android 包名 `com.example.fread`；仓库目录名仍为 `FreadBook`）
> 版本：1.0.0.0（对外显示/Windows/Android 版本；`pubspec.yaml` 的 SemVer 仍写 `1.0.0+1`，四段版本号在 `windows/runner/Runner.rc` 与 `android/app/build.gradle.kts` 显式设置）
> 作者：风神翼龙 / FSYL001 / 纯白蒲公英
> 官网：`fread.fsyl001.sbs`　作者博客：`link.fsyl001.sbs`
> GitHub 仓库：`https://github.com/FSYL001/FReadBook`（公开）
> 技术栈：Flutter 3.50.4（Dart 3.14.4），Windows + Android
> 数据策略：全部本地保存，不联网、不上传

---

## 1. 当前交付状态

| 项目 | 状态 |
| --- | --- |
| 核心功能（导入、书架、阅读、设置、数据备份） | 已完成并提交源码 |
| Windows Release | 已构建，并在真实 Windows 桌面上做过界面实测（见第 7 节） |
| Android Release APK | 已构建通过；**没有可用的真机/模拟器，未做实机运行验证** |
| 自动化测试 | `flutter test` 共 **70 个通过**（最终数量以实际运行为准） |
| 静态分析 | `flutter analyze`：`No issues found!` |
| Git | 已初始化并分阶段提交（`git log` 查看） |
| 书源 / 云同步 / TTS | 仅占位或数据结构预留，本期未实现 |

### 交付产物（仅存放在本机 `dist/`，未纳入 Git）

- Windows 文件夹：`dist\Fread-Windows-x64\`，入口 `Fread.exe`
- Windows 压缩包：`dist\Fread-Windows-x64.zip`
- Android 安装包：`dist\Fread-v1.0.0.0-android.apk`

> `dist/` 已写入 `.gitignore`；`build/` 也不入库，重新编译即可得到。
> 最终产物以当前源码重新构建后复制生成。

### 最新一轮新增与修复（2026-12-23，真无缝跨章翻页、设置入口位置与 1.0.0.0）

- **排版设置入口位置修正**：`AI拆分 / 角色管理 / 朗读引擎` 从「排版设置」面板内部移出，改为在阅读设置**主面板的「排版设置」入口下方横向排成一行**（三个等高芯片式按钮）；AI拆分可进入设置栏，角色管理与朗读引擎灰色禁用不可点。AI 拆分设置栏返回键回到主面板。排版设置面板内只保留行距、段距、页边距。
- **段评图标替换为指定 SVG**：按需求提供的描边式对话气泡路径（左下小尖角、圆形/椭圆主体、`fill=none stroke-width=1.7`）通过 `SvgPicture.string` 渲染，数字居中叠在气泡主体中心；不再使用旧的粉色胶囊/自绘椭圆。
- **滚动模式真无缝跨章**：滚动模式改为把全书所有章节的段落扁平化为一个连续 `ScrollablePositionedList`（`_scrollItems` 记录全局下标 → 章节/段落），删除章节末尾的「继续下滑进入下一章」按钮及 overscroll 跳章逻辑；一屏可同时显示上一章末尾与下一章开头。`_goToChapter`、目录/搜索/书签/CFI 跳转使用全局下标；对靠近书末、内容不足一屏导致 `initialScrollIndex` 被回弹的情况，用 post-frame `jumpTo` + 进度锁 + 用户滚动解锁处理，避免 CFI/搜索跳转被误判为上一章。滚动进度按当前视口顶部段落所在章节和偏移更新，`_onPointerSignal` 不再拦截滚轮。
- **分页模式真无缝跨章**：`ReaderPaginator.paginateChapters` 支持跨章节连续分页（`PageUnit.chapterIndex`、`PagedPage.startChapterIndex`），上一章末页剩余高度继续排入下一章；阅读页以章节窗口（当前章前后若干章，近边界自动扩展）生成页面，`PageView` 页面可包含相邻两章，翻页/点击/滑动/滚轮跨章不再跳回下一章页首；`_applyPagedPosition`、进度、CFI、段评/链接/选字/笔记均按每个 unit 所属章节索引处理。
- **关于页新增 GitHub 仓库地址**：`AppConfig.github = https://github.com/FSYL001/FReadBook`；关于页「作者与链接」新增可点击的「GitHub 仓库」项，`_openLink` 支持完整 URL 与自动复制兜底。
- **版本与发布**：对外版本改为 `1.0.0.0`（About/设置页显示、Windows exe `FileVersion/ProductVersion = 1.0.0.0`、Android `versionName = "1.0.0.0"`、`versionCode = 1`）；构建产物重新打包为 `dist\Fread-v1.0.0.0-android.apk`、`dist\Fread-Windows-x64.zip` 并上传 GitHub。
- **测试**：新增跨章连续分页单元测试、分页模式同屏跨章测试、滚动模式连续衔接测试、关于页版本与 GitHub 地址测试、段评气泡居中测试，共 **70 个全部通过**。

### 上一轮新增与修复（2026-12-22，EPUB 标准与品牌统一）

- **软件改名**：所有 Dart 导入从 `package:novelreader` 改为 `package:fread`；`pubspec.yaml` 包名、Windows 工程/可执行文件/窗口标题、Android namespace/package/MainActivity 路径、备份格式标记、环境变量优先名等同步改为 Fread/fread；旧环境变量 `FREADBOOK_DATA_DIR`、旧备份标记 `freadbook-backup` 与 Windows 数据目录 `%APPDATA%\NovelReader\FreadBook` 保持兼容，确保旧数据不丢。
- **EPUB 标准适配**：新增 `lib/core/epub/epub_css.dart`（CSS 解析、选择器、层叠、单位/颜色、@import/@media、盒子/文字样式）、`epub_html_reader.dart`（XHTML/HTML5 → ContentBlock，支持语义块、表格、ruby、SVG 图片/文字、外部链接、行内/块级 CSS 盒子）、`epub_cfi.dart`（CFI 解析/生成/范围/断言/转义与阅读位置双向定位）；解析器接入 CSS 资源、UTF-16 BOM、SVG 图片/矢量封面、manifest fallback、非线性 spine 项和 CFI 来源路径；正文渲染支持 CSS 颜色/背景/按边绘制的边框/圆角/内边距/对齐、`list-style:none` 与外部链接点击；通过 `flutter_svg` 渲染 SVG 详情图/封面；`BookContent.parserVersion` 升级到 3。阅读进度额外保存 EPUBCFI（并写入备份），打开 EPUB 时优先用 CFI 定位，失效时回退章节 + 偏移。
- **段评图标**：曾改为圆形/椭圆气泡；本轮已替换为需求指定的 SVG 描边对话气泡（见最新一轮）。
- **排版功能入口**：曾加入「AI拆分 / 角色管理 / 朗读引擎」；本轮已移到阅读设置主面板「排版设置」入口下方并横向排列（见最新一轮）。
- **书架多选返回**：多选状态下系统返回键 / ESC 仅退出多选，不离开书架；全局 ESC 统一走 `Navigator.maybePop()`，让书架 `PopScope` 收到返回事件。
- **测试新增**：CSS 层叠/选择器/盒子、HTML 语义/外部链接、CFI 解析/范围/定位、EPUB CFI 来源往返、AI 设置栏、书架多选返回/ESC 等。

### 此前一轮新增与修复（2026-12-22）

- **选字菜单修复**：不再返回没有定位的自定义 Material（之前会被 Overlay 拉成整屏白色，也就是阅读时“白色块/复制时全屏变白”的原因）；改用 `TextSelectionToolbar` 的水平圆角胶囊工具栏，按钮为「复制 / 分享 / 笔记 / 段评」。
- **段评**：选中文字后在菜单点「段评」，弹出「写段评」对话框；保存后进入 `Book.paragraphComments`，在阅读页菜单「书签」面板新增的「段评」标签里查看、跳转、删除；备份导出/合并且包含段评（按 id 去重）。
- **EPUB 书内链接**：解析 `<a href>`，把书内文档路径 + 片段锚点换算成「章节索引 + 章内字符偏移」；书内自带目录页的条目可以直接点击跳章，`#anchor` 会定位到锚点。解析结果写入 `InlineRun.linkChapter/linkOffset`。
- **旧 EPUB 内容自动升级**：`BookContent.parserVersion`（当前 3）。打开旧缓存时会用原始 EPUB 重新解析；只有章节数量和标题序列一致才替换，保证阅读进度不错位（已用真实书库副本验证通过）。升级后书内目录链接、分卷信息、CSS 与 CFI 来源路径生效。
- **章节末尾连续阅读（历史方案，已升级）**：旧版滚动模式在章节末尾显示「继续下滑进入下一章」，继续滚动会整章切换；本轮已改为全书连续滚动 + 跨章连续分页（见最新一轮）。
- **书架分组文件夹**：「全部」视图里，每个自定义分组以一个文件夹卡片占用一本书的网格位置，封面用组内前 4 本书的封面按 2×2 排布；点击文件夹进入该分组的书籍列表页（`GroupShelfPage`）。分组筛选标签文字显式居中。
- **设定页个人资料**：资料卡放大（头像 88、加高内边距），右上角新增「⋮」菜单 →「编辑资料」，可编辑昵称与个人简介；新增默认简介「在文字里，遇见更大的世界。」；删除「点击头像可更换」提示（头像仍可点击更换）。
- **品牌信息**：应用名统一为 **Fread**（代码包名 `fread`）；Windows 窗口标题「Fread」、可执行文件 `Fread.exe`、Android 启动器显示「Fread」、书架标题栏显示「Fread」；关于页展示 Fread、作者（风神翼龙 / FSYL001 / 纯白蒲公英）、官网 `fread.fsyl001.sbs`、作者博客 `link.fsyl001.sbs`（点击用系统浏览器打开；失败自动复制地址），并支持打开字体许可弹窗。
- **数据目录保持兼容**：Windows 数据目录仍固定为 `%APPDATA%\NovelReader\FreadBook`，不随 exe 元数据中的名称变化而迁移。

#### 追加修复（同轮，针对 Win/手机复测反馈）

- **“莫名纯色块盖住文字”定位并修复**：Release 里的纯灰块是 Flutter 的 `ErrorWidget`（debug 为红块），不是背景或图片；旧实现每段独立 `SelectableText` + 自定义 `contextMenuBuilder`，在鼠标右键/拖动选区与翻页、阅读菜单叠加时会触发框架断言/构建异常。现改为 `SelectionArea` + `Text.rich`，全局只注册一套选区委托，并让外层阅读页只响应主按键；已用真实书库副本在 Windows 复现旧异常路径，切换后反复操作无异常。旧 `SelectableText` 的右键/选区路径不再使用。
- **多行/跨段选字**：`SelectionArea` 支持跨段拖选/长按扩展选区；选字菜单保持横向小圆角胶囊（复制 / 分享 / 笔记 / 段评，无选区时整页不再被覆盖）。
- **段评规则与图标**：只有选区完整落在同一段时才显示「段评」，跨段选择自动隐藏；点「段评」时整段作为引用。已有段评的段落右侧显示评论气泡，气泡内写段评数量；点击气泡打开段评面板，可查看该段全部段评、继续发表、删除。段评在滚动与分页模式共用右侧 28px 留白栏（分页测量同步收窄，避免文字与气泡重叠）。
- **深色/浅色全局切换**：阅读页底部切换会同时调用 `setThemeMode`，整个应用切换深/浅色；深色主背景、卡片和阅读深色统一改用 `#262626`（旧近黑 `#1E1E1E` 在读取设置时自动迁移；纯黑仍作为独立背景选项保留）。设计系统 `design.dart` 的深色 surface 系列同步围绕 `#262626` 调整。
- **分组文件夹细节**：空分组不再显示 4 个占位封面（保持空白文件夹）；文件夹图标移到封面右上角。
- **分页双向无缝翻页（历史方案，已升级）**：旧版分页模式支持点击/滑动/滚轮跨章；本轮已升级为同一页可混合相邻两章的连续分页，滚动模式也改为全书连续滚动（见最新一轮）。
- **测试与验证**：自动化测试增至 50 个全部通过；`flutter analyze` 无问题。Windows 调试版使用真实 EPUB 书库副本实际验证了跨段选字、右键菜单、段评入口与旧灰块触发路径，未再出现 ErrorWidget。

---

## 2. 功能完成清单

### 启动与导航
- [x] 启动即书架，底部固定「书架 / 书源 / 设定」三个标签；书源标签不可点击（`enabled: false`）。
- [x] 主题模式：跟随系统 / 浅色 / 深色；5 个预设主题色 + 自定义主题色（RGB 取色盘）。
- [x] 中文本地化：`GlobalMaterialLocalizations.delegates`，界面为简体中文。
- [x] 全局 ESC：交给 `Navigator.maybePop`；阅读页用 `PopScope` 接管并实现「2 秒内按 3 次返回」规则，其余页面直接返回上一级。

### 书架
- [x] 自适应列数封面网格；空书架引导；底部「导入书」按钮。
- [x] 导入 `.txt` / `.epub`，支持一次选多个文件；导入中显示进度文案。
- [x] 重复书提示（覆盖 / 取消）；EPUB 无目录时「智能识别 / 保持原样 / 取消导入」。
- [x] TXT 编码识别（UTF-8、GB18030/GBK、Big5、UTF-16 含 BOM 与启发式）。
- [x] 多选模式：置顶/取消置顶、移动分组、删除（二选一确认弹窗）。
- [x] 单书「⋯」菜单：书籍详情、分组等；详情面板可改分组/标签/删除。
- [x] 分组筛选 chips；分组管理页（新建/重命名/删除）；未分组筛选。
- [x] 「全部」视图把自定义分组显示为文件夹卡片（占用一本书的位置，组内前 4 本书封面 2×2；空组保持空白，不显示占位封面；文件夹图标在封面右上角），点击进入 `GroupShelfPage` 分组书单；筛选标签文字居中。
- [x] 置顶标记、封面、进度文案（未开始 / 读到第 x 章 · 还剩 y 章）。
- [x] TXT 长按封面可更换封面（JPG/PNG/WEBP/BMP）。

### 阅读页
- [x] 自动恢复上次章节与字符偏移；重新打开定位准确。
- [x] EPUB 书内超链接：自带目录页条目可直接点击跳章/跳锚点；解析为 `InlineRun.linkChapter/linkOffset`。
- [x] 三种翻页方式：滚动、无动画分页、平移分页；章节间真无缝衔接（滚动模式全书连续，分页模式同一页可同时排入上一章末尾与下一章开头）。
- [x] 滚动模式使用 `ScrollablePositionedList`；分页用 `PageView`，分页内容由 `Paginator` 统一测量与渲染样式。
- [x] 顶部菜单：返回、书名、当前章节名、搜索按钮；底部菜单：上一章、进度条（可点/拖动跳转，按全书进度定位到章+偏移）、下一章、目录/书签/深色(浅色)/设置；底部页脚显示进度百分比与时间。
- [x] 菜单 5 秒自动隐藏；分页模式任意点击中间或 30%/70% 翻页逻辑；滚动模式点一下显示菜单。
- [x] 目录面板：按卷/章层级、当前章高亮、点击跳转、自动滚动到当前章。
- [x] 本书内搜索：按章节分组、命中淡红高亮、显示章节标题与上下文、点击结果跳回阅读页并定位。
- [x] 书签/笔记/段评面板：添加当前页书签、删除书签/笔记/段评（确认弹窗）、点击跳转；无内容时提示长按选字。
- [x] 段评：`SelectionArea` 支持跨段多行选字；只有选区位于单段时菜单才出现「段评」，针对整段写评价；已有段评的段落右侧显示需求指定的描边对话气泡 SVG + 居中数量，点击可查看、继续发表段评；数据存入 `Book.paragraphComments`，备份导出/合并同步支持（按 id 去重）。
- [x] 选字菜单：`TextSelectionToolbar` 横向圆角小工具栏，按钮为复制 / 分享 / 笔记（单段选区增加段评）；`SelectionMenuRegistry.extraActions` 预留扩展；桌面端选中后右键弹出。
- [x] 章节首尾连续阅读：滚动模式为全书连续 `ScrollablePositionedList`（不再有「继续下滑进入下一章」断点，一屏可同时出现上一章末尾与下一章开头）；分页模式使用 `paginateChapters` 跨章连续分页（同一页可同时出现上一章末尾与下一章开头），支持点击、左右/上下滑动、鼠标滚轮。
- [x] 笔记编辑弹窗（标题/正文）、保存到书库。
- [x] 字号 A−/A+、字体面板（中文/英文标签、2 列列表、预览、选中勾）、背景预设、自定义背景（HSV 色盘 + 色相条 + RGB 滑杆 + 10 个收藏色位 + 保存）、排版（行距/段距/页边距滑杆与预设）、翻页方式，全部即时生效并持久化。
- [x] 阅读计时：仅在前台且当前路由时累计；退出/切后台/失焦自动保存；总时长与每本时长同步累计。
- [x] 状态显示：Android 显示时间/电量（battery_plus），桌面显示时钟。
- [x] Windows ESC 三次返回提示 Snackbar「再按 N 次返回书架（2 秒内按 3 次）」；Android 系统返回走同一逻辑。

### 设定
- [x] 个人信息栏：可更换头像（file_picker 选图，限制格式与大小）。
- [x] 个人资料卡放大，右上角「⋮」→「编辑资料」：可编辑昵称与个人简介；含默认简介；已移除“点击头像可更换”文案。
- [x] 主题模式、主题色（含自定义）。
- [x] 阅读偏好页（复用阅读设置控件，含恢复默认阅读设置）。
- [x] 存储信息页（数据根目录、可复制路径、各类数据占用、自动备份说明）。
- [x] 语言（仅简体中文）。
- [x] 数据管理：导出 JSON、导入 JSON、恢复上次自动备份、清空全部数据（两次确认；清空前自动备份且保留自动备份）。
- [x] 关于页（Fread 品牌信息、作者、官网、作者博客与 GitHub 仓库 `https://github.com/FSYL001/FReadBook` 链接、版本 `1.0.0.0`、开源字体许可弹窗）。
- [x] 阅读页「深色/浅色」同步切换整个应用主题，深色主背景使用 `#262626`。
- [x] 云同步占位页（说明不联网，引导用数据管理迁移）。
- [x] 书源占位页。

### 数据与备份
- [x] JSON 原子写入（临时文件 + replace）；设置保存串行写队列；阅读进度 800ms 防抖，退出/切后台/页面销毁 flush。
- [x] 自动备份：导入数据、恢复、清空数据前自动生成，保留最近 5 份。
- [x] 备份内容：书籍信息、阅读进度、阅读设置、主题、书签、笔记、段评、分组、阅读时长。
- [x] 导入备份匹配：书名+作者一致（TXT 还要求字数一致）；匹配到则恢复进度并合并书签/笔记；未匹配先记录为 `PendingRestore`，导入同书后自动恢复；导入前自动备份。
- [x] 备份不包含书籍文件本体、封面与头像；恢复设置时不覆盖头像。

### 资源与工程
- [x] 内置字体与许可：`NotoSerifSC`、`NotoSansSC`、`LXGWWenKai`、`Literata`、`Inter`（SIL OFL 1.1），`assets/fonts/licenses/`。
- [x] 应用图标：`assets/icon/app_icon.png`；Android mipmap 与 Windows `windows/runner/resources/app_icon.ico` 已替换（`tool/gen_icons.py` 生成）。
- [x] Windows 窗口标题「Fread」；资源信息：ProductName「Fread」、FileDescription「Fread - 本地 TXT / EPUB 阅读器」、OriginalFilename `Fread.exe`、FileVersion/ProductVersion `1.0.0.0`。
- [x] Android 应用名「Fread」、包名 `com.example.fread`，minSdk 26。
- [x] 品牌与链接：作者「风神翼龙 / FSYL001 / 纯白蒲公英」，官网 `fread.fsyl001.sbs`，作者博客 `link.fsyl001.sbs`，GitHub 仓库 `https://github.com/FSYL001/FReadBook`；关于页可点击打开（新增 `url_launcher` 依赖）。
- [x] `main.dart` 支持开发/测试用环境变量 `FREAD_DATA_DIR` 覆盖数据目录（兼容旧名 `FREADBOOK_DATA_DIR`）。
- [x] 文档与示例：`README.md`、本文件、`samples/` 三本示例。

---

## 3. 未完成 / 预留功能

### 3.1 书源
- 书架底部「书源」标签处于禁用状态；`lib/screens/booksource/book_source_page.dart` 为空状态占位页。
- 当前没有任何网络访问代码，也没有网络相关权限。
- 后续接入建议：
  1. 新增 `BookSource` 模型与解析接口，支持搜索/详情/目录/正文四步抓取；
  2. 新建 `BookSourceService`（网络请求、缓存、并发限制、编码识别、UA 与超时）；
  3. 在 `Book` 中增加来源字段，并扩展导入/书架以支持“在线书”；
  4. 增加书源管理页与搜索页；阅读页复用现有章节结构即可。

### 3.2 云同步
- `lib/screens/settings/cloud_sync_page.dart` 为占位页，只提示数据都在本机，建议通过数据管理迁移。
- 没有账号体系、后端接口或密钥存储。若要实现，建议先做“手动导出到网盘/文件夹”的半自动方案，再考虑登录同步。

### 3.3 TTS（语音朗读）
- 已预留：
  - `lib/models/tts_models.dart`：`TtsEngineKind`、`TtsPlaybackState`、`TtsVoice`、`TtsSynthesisConfig`、`SpeechSentence`、`ChapterSpeechScript`（句子偏移、说话人、音色映射、`speakerVoiceMap`）。
  - `lib/services/tts/tts_provider.dart`：`TtsProvider` 抽象、`TtsPlaybackEvent`、`OnlineTtsProvider`/`LocalTtsProvider` 扩展点、`TtsController` 骨架（含 `attachProvider`、`setConfig`、`loadScript`）。
  - 阅读设置主面板的「排版设置」入口下方已有横向排列的「朗读引擎」灰色占位入口（不可点击）；尚无实际朗读/正在朗读状态。
- 接入步骤建议：
  1. 实现具体 `TtsProvider`：
     - **本地**：Android 用系统 `TextToSpeech`（如 `flutter_tts`）；Windows 可用 SAPI/OneCore（或自带离线引擎，注意语音包许可）。
     - **在线**：按服务商实现 `initialize`、`listVoices`、`updateConfig`、`speak`、`speakScript`、`pause/resume/stop`；密钥只保存在本机（如放入 `SettingsService`/安全存储），**不要写入导出的备份 JSON**。
  2. 实现 `TtsController` 的 `play/pause/resume/stop/nextSentence`：按 `ChapterSpeechScript.sentences` 顺序推进，逐句调用 `speak`；通过 `speech.speakerId` → `speakerVoiceMap` → `voiceId` 切换音色（`ChapterSpeechScript.resolveVoice` 已提供辅助）。
  3. 从章节生成脚本：`Chapter.plainText` 按句号/问号/叹号/换行切分，记录每句 `startOffset/endOffset`；说话人识别可先留空，后续接入 AI/规则标注 `speakerId` 并填充 `speakerVoiceMap`。
  4. 阅读页接入：新增“听书”按钮，播放时高亮当前 `SpeechSentence`（用 `startOffset/endOffset` 定位），翻页/退出时暂停或停止；在 `AppLifecycleState.paused` 时停止/暂停并保存进度。
  5. 数据模型完整；导入/导出暂不包含朗读状态。

### 3.4 其它未做项
- **语言**：仅简体中文，界面字符串为硬编码中文；新增语言需要接入 `intl`/ARB 本地化。
- **导入字体**：字体面板提示“暂不支持导入字体”，只可选系统字体与内置开源字体。
- **文件关联**：Windows 未注册 `.txt/.epub` 文件关联，也未做“打开方式”传参；只能应用内导入。
- **Windows 单实例**：未限制多开（多开同时改同一数据目录有风险，建议只开一个）。
- **安装包/签名**：Windows 为绿色文件夹/zip，没有 MSI 安装程序与代码签名；Android 使用调试证书（见第 6 节）。
- **TTS / 书源 / 云同步**：见上。

---

## 4. 数据存储

### 4.1 数据根目录

| 平台 | 位置 |
| --- | --- |
| Windows | `%APPDATA%\NovelReader\FreadBook`（在 `AppServices._defaultDataRoot()` 中**显式固定**，不随 exe 资源信息变化） |
| Android | `getApplicationSupportDirectory()`，即应用私有目录（包名 `com.example.fread`） |
| 测试/开发 | 环境变量 `FREAD_DATA_DIR` 可覆盖根目录（`lib/main.dart`，兼容旧名 `FREADBOOK_DATA_DIR`） |

> Windows 数据目录仍固定为 `%APPDATA%\NovelReader\FreadBook`：路径里的旧名称是历史兼容路径，显示名已统一改为 Fread，但代码刻意固定同一路径，**不要改动 `_defaultDataRoot()` 的 Windows 分支**，否则用户已有数据会“消失”（文件仍在磁盘，但应用看不到）。

### 4.2 目录内容

```
<root>/
├─ library.json                书库、进度、书签、笔记、分组、阅读时长、待恢复记录
├─ settings.json               主题、阅读设置、头像路径、自定义背景色位
├─ files/<bookId>.<ext>        导入的原始文件副本（TXT/EPUB）
├─ books/<bookId>/chapters.json  解析后的章节与富文本内容
├─ books/<bookId>/images/      EPUB 内嵌图片
├─ covers/<bookId>.<ext>      封面（自动生成或用户更换）
├─ avatars/avatar.<ext>       头像
└─ backups/                   自动备份（最多保留 5 份）与 latest.txt
```

### 4.3 内容结构要点
- 阅读内容用 `Chapter.blocks`（`ContentBlock`）表达，块内是 `InlineRun`（文本/图片、粗体/斜体等），并维护与 `plainText` 的字符偏移映射；搜索、选字、笔记、分页都基于偏移。
- `LocalStore` 的 JSON 写入：先写临时文件再替换；`SettingsService.save` 有串行写队列；`LibraryService` 进度/时长 800ms 防抖并在 `flush()` 等待落盘。
- 导出的 JSON 备份不包含正文内容和图片，因此跨设备时还需要重新导入原书文件；数据恢复通过书名+作者（TXT 加字数）匹配。

---

## 5. 代码结构

```
lib/
├─ main.dart                 入口：bootstrap 服务，读取 FREAD_DATA_DIR（兼容 FREADBOOK_DATA_DIR）
├─ app.dart                  MaterialApp、主题、Provider、全局 ESC 快捷键
├─ core/
│  ├─ app_config.dart        应用名、版本、支持的扩展名、备份版本、窗口默认尺寸等
│  ├─ design.dart            颜色/字体/圆角/间距 tokens 与明暗主题构建
│  ├─ parsers/txt_parser.dart   TXT 编码检测与章节/分卷解析
│  ├─ parsers/epub_parser.dart  ZIP/OPF/NAV/NCX 解析、嵌套目录、富文本与图片
│  ├─ epub/epub_css.dart       CSS 解析、选择器匹配与层叠
│  ├─ epub/epub_html_reader.dart  XHTML/HTML5 → ContentBlock（CSS 盒子、链接、语义元素）
│  ├─ epub/epub_cfi.dart       EPUBCFI 解析/生成与阅读位置双向定位
│  ├─ reader/reader_typography.dart  阅读排版样式
│  ├─ reader/paginator.dart  分页测量（PagedPage，样式与渲染共用）
│  ├─ reader/book_search.dart  章节全文搜索
│  └─ utils/                  id、格式化、图片尺寸解析
├─ models/
│  ├─ chapter.dart           InlineRun / ContentBlock / Chapter / BookContent
│  ├─ book.dart              Book / Bookmark / Note / BookGroup
│  ├─ reading_settings.dart  字体目录、背景预设、行距与 ReaderSettings
│  ├─ app_settings.dart      主题色、AppSettings
│  ├─ backup.dart            备份条目与待恢复记录
│  └─ tts_models.dart        TTS 预留数据结构
├─ services/
│  ├─ app_services.dart      bootstrap 与默认数据根目录
│  ├─ app_paths.dart         数据目录结构
│  ├─ local_store.dart       本地 JSON/字节读写与原子写入
│  ├─ settings_service.dart  设置读写（串行保存）
│  ├─ library_service.dart   书库、进度、书签、笔记、分组、阅读时长、内容缓存
│  ├─ import_service.dart    解析 TXT/EPUB 为 ParsedBook；EPUB 图片补尺寸
│  ├─ backup_service.dart    导出/导入/自动备份/恢复/清空
│  └─ tts/tts_provider.dart  TTS 抽象与 Controller 骨架
├─ screens/
│  ├─ home_shell.dart
│  ├─ bookshelf/             bookshelf_page / book_cover / book_detail_sheet / group_pages
│  ├─ reader/                reader_page / reader_settings_panel / reader_settings_widgets /
│  │                         reader_widgets / catalog_sheet / search_page / bookmark_note_sheet
│  ├─ booksource/            book_source_page（占位）
│  └─ settings/              settings_page / theme_color_page / reader_preferences_page /
│                            storage_page / language_page / about_page / data_page / cloud_sync_page
└─ widgets/                  common（通用 Scaffold/设置项/弹窗/空状态）、color_picker
```

---

## 6. 关键实现注意事项（改动前请先读）

1. **不要用 `flutter/material.dart`**：Flutter 3.50 环境中的 Material 组件是独立包 `package:material_ui/material_ui.dart`；主题、按钮等全用它。本地化用 `GlobalMaterialLocalizations.delegates`，`pubspec.yaml` 没有直接依赖 `flutter_localizations`。
2. **阅读页滚动定位**：`scrollable_positioned_list` 会通过 `PageStorage` 恢复旧位移，切换章节时新列表会读到上一章残留的位置，导致章节标题被裁掉。`reader_page.dart` 中的 `_ReaderScrollScope` 为每次 `chapterIndex + \_scrollResetCounter` 提供独立 `PageStorage` 作用域，不要删除。
3. **dispose 期间不能 notifyListeners**：阅读页销毁时最后一次进度/时长保存被放入 `scheduleMicrotask`；若改回同步 `_saveProgress()`，Flutter 会报 `setState() called when widget tree was locked`（release 下断言关闭但行为不干净）。
4. **阅读页不能使用 `pumpAndSettle`**：时钟/计时器每秒触发帧，widget 测试中应定量 `pump(Duration)`；测试另需 `tester.runAsync` 处理真实文件 I/O（参见 `test/app_flow_test.dart`）。
5. **翻页测量与渲染共用样式**：`Paginator` 与 `_buildSelectableText` 必须使用同一份 `reader_typography.dart` 样式，否则分页边界会裁行或留白。
6. **数据目录**：见 4.1；Windows 不要改 `_defaultDataRoot()`。
7. **设置/进度落盘**：`SettingsService` 保存是串行队列；`LibraryService` 进度 800ms 防抖，退出阅读/切后台/导出/清空等操作前应调用 `flush()`。阅读页退出时最多等待 flush 800ms，剩余写入在后台队列继续完成，避免慢磁盘卡住返回。
8. **书签/笔记与偏移**：笔记按章节 index + 字符偏移定位；修改章节解析逻辑时要保持 `plainText` 偏移映射稳定，否则旧数据会错位。
9. **字体资源**：`pubspec.yaml` 已声明 5 个字体文件及许可目录；新增字体请同时更新字体目录常量、字体面板和 `assets/fonts/licenses/`。
10. **图标**：界面只使用 Material Icons（无 Emoji 图标）；如需改图标，修改 `assets/icon/app_icon.png` 后运行 `tool/gen_icons.py`（需要 Pillow）重新生成 Android mipmap 和 Windows `app_icon.ico`。
11. **示例文件**：修改示例生成逻辑后执行 `dart run tool/gen_samples.dart` 重新生成 `samples/`。
12. **选字与段评**：正文用 `SelectionArea` 包住 `Text.rich`（`Text` 可被 `SelectionArea` 选中），不要再改回每段独立的 `SelectableText`；选字菜单由 `SelectionArea.contextMenuBuilder` 返回 `TextSelectionToolbar`，不要返回裸 `Material`（会被 Overlay 拉满整屏）。菜单按钮必须使用弹出时捕获的 `_selectionText`，因为点击工具栏时原选区可能已折叠。`_singleBlockForSelection()` 决定是否显示段评；跨段选区不得显示段评。段评图标依赖 build 中对 `paragraphComments.length` 的 `context.select` 订阅，改动数据结构时保持该订阅以刷新数量。
13. **EPUB 书内链接**：`InlineRun.linkChapter/linkOffset` 是解析后的链接，`linkHref` 是外部链接；解析阶段临时字段 `linkPath/linkFragment` 不持久化；`sourceCfi/sourceOffset` 记录 DOM 来源以支持 CFI 定位。`BookContent.parserVersion` 当前为 3，`LibraryService.loadContent()` 会自动升级旧 EPUB 内容（章节数量和标题完全一致才替换，进度不丢）。
14. **跨章无缝翻页**：滚动模式把全书段落扁平化为 `_scrollItems`，用一个 `ScrollablePositionedList` 连续渲染；章节末尾不再有按钮/overscroll 跳章。程序化跳转（打开书、目录/搜索/书签/CFI、切回滚动、章节按钮）会设置 `_pendingScrollTarget`，在 post-frame 用 `itemScrollController.jumpTo` 精确定位，并置 `_ignoreScrollPositionUpdates=true` 直到用户触碰/滚轮滚动；`_onScrollPositions` 在锁定期忽略位置更新，避免内容不足一屏或靠近书末回弹时把目标章节误判回上一章。分页模式由 `ReaderPaginator.paginateChapters` 按章节窗口连续分页（`_pagedWindowStart/_pagedWindowEnd`），近边界自动扩展；`_turnPage` 在窗口边界扩展并延迟重试，不要改回按单章分页/跳章。`_pagedWheelAccum` 保留 24px 阈值与 180ms 节流。
15. **阅读页输入按键**：`_onPointerDown` 只接受主按键（`(e.buttons & kPrimaryButton) != 0`）；右键/中键必须留给文字选择（选区菜单，桌面端右键呼出）。若去掉这个过滤，右键会在打开选区菜单的同时触发阅读页点击/翻页/阅读菜单，可能重现框架 `_elements.contains(element)` 断言和 Release 灰色 ErrorWidget 块。
16. **深色色号**：深色主背景统一为 `#262626`（`ReaderSettings.darkBackgroundColor`）；旧 `#1E1E1E` 在 `ReaderSettings.fromJson` 中自动迁移。`SettingsService.toggleReaderDark()` 同时切换阅读背景与整个 App 的 `themeMode`，不要再只改阅读背景。
17. **段评图标**：使用需求指定的 SVG（`_commentBubbleSvg`，左下小尖角描边气泡）经 `SvgPicture.string` + `colorFilter` 着色，数字绝对居中叠放在气泡主体中心；不要改回 `StadiumBorder`/圆角矩形/纯圆形容器。
18. **版本号 1.0.0.0**：`pubspec.yaml` 的 `version` 只能是三段 SemVer（当前 `1.0.0+1`）；对外四段版本由 `AppConfig.version`（关于/设定显示）、`windows/runner/Runner.rc`（exe 文件版本 1,0,0,0 / "1.0.0.0"）与 `android/app/build.gradle.kts`（`versionName = "1.0.0.0"`）控制。修改版本时四处与 `dist` 文件名、README/HANDOVER 要同步。

---

## 7. 测试与验证记录

### 7.1 自动化测试（最终结果）

- `flutter analyze`：`No issues found!`
- `flutter test`：**70 个全部通过**
  - `test/txt_parser_test.dart`：编码检测、章节/分卷、无章节兜底
  - `test/epub_parser_test.dart`：目录/嵌套/锚点/图片/无目录智能切分/空白处理、SVG 封面与插图
  - `test/backup_test.dart`：导出导入、匹配恢复、待恢复、自动备份等
  - `test/paginator_test.dart`（4 个）：分页测量与文本完整性、空章节、跨章节连续分页（同一页混合相邻两章、文本不丢、页码定位）
  - `test/book_search_test.dart`：搜索结果与偏移
  - `test/epub_standards_test.dart`（14 个）：CSS 选择器/层叠/@import/颜色、盒子与行内样式、单边/多边边框、list-style:none、HTML 语义/外部链接、CFI 解析/范围/转义/侧偏/阅读位置双向定位
  - `test/app_flow_test.dart`（11 个界面流程测试）：
    1. 书架 → 打开书 → 菜单出现 → 5 秒自动隐藏 → 返回一次提示“再按 2 次返回书架” → 2 秒内共 3 次返回书架
    2. 分页模式：无动画/平移翻页后进度偏移增加；切回滚动模式正常
    3. 设置面板：切到平移、字号 +1、字体切换到霞鹜文楷、行距预设「大」= 2.05、进入排版设置；验证 AI拆分/角色管理/朗读引擎位于主面板排版设置下方、横向排列、未启用项不可点，AI 设置栏内容与返回行为
    4. 本书内搜索：按章节显示结果，点击结果跳转并记录到对应章节
    5. 自定义背景：保存到色位、切换背景后再点色位应用
    6. 滚动模式：章节连续衔接，同一屏上下同时显示第一章与第二章（不再有「继续下滑进入下一章」按钮）
    7. 分页模式：点击、上下滑动、左右滑动、滚轮都能跨章来回
    8. 多页章节：从第一章末页翻到第二章首页，再反向翻回第一章末页
    9. 滚动模式：章首继续向上滚动可看到上一章末尾
    10. 分页模式：章节边界同一页上下同时显示第一章末尾与第二章开头
    11. 关于页显示 `1.0.0.0` 版本与 GitHub 仓库地址
  - `test/reader_features_test.dart`（8 个）：
    1. EPUB 书内链接解析为章节索引与锚点偏移
    2. 选字菜单是小圆角工具栏（TextSelectionToolbar），并可写段评保存
    3. 点击书内目录链接跳转到对应章节和锚点位置
    4. 跨段选择时隐藏段评，单段选区才显示段评
    5. 有段评的段落显示 SVG 评论气泡和数量（数字居中），点开可查看并继续评论
    6. 阅读页深色/浅色切换整个应用主题，深色使用 #262626
    7. 设定页资料卡编辑昵称与个人简介
    8. EPUB 打开时优先按已保存的 CFI 定位，并继续写回 CFI
  - `test/shelf_folder_test.dart`（2 个）：全部书架分组显示为文件夹卡片、空组无占位封面、文件夹图标在右上角、筛选标签文字居中、点击进入分组；书架多选状态下返回键/ESC 只退出多选
- 测试数量说明：第一版 38 个 → 上一轮 50 个 → 2026-12-22 轮 67 个 → 本轮新增跨章节连续分页（1）、分页同屏跨章（1）、关于页版本/GitHub（1）共 3 个；滚动连续衔接通过改写原滚动跨章测试覆盖，气泡居中与设置入口位置断言并入现有测试，共 **70 个**。

### 7.2 Windows 实机验证（真实 Release）

已验证过的操作：
- 使用系统文件选择框导入 TXT（含一本 106 万字、445 章的 GB18030 大文件，编码识别为 GB18030，正文和章节正常）；导入 EPUB（示例《星海拾遗》3 章，含分卷/粗体/斜体/引用/图片）。
- 书架显示、自适应列数、置顶、分组 chips、进度文案（“读到第 3 章 · 还剩 0 章”）与底部导航。
- 打开阅读页恢复章节位置；滚动模式上下滚动；目录面板显示分卷与当前章高亮，点击跳转；修复章节顶部裁切后标题完整显示。
- 菜单出现与 5 秒自动隐藏；ESC 一次在阅读页只弹出“再按 2 次返回书架”；2 秒内连续 3 次返回书架；其他页面 ESC 返回。
- 阅读设置面板：A+ 从 19 调到 21 即时重排；切换中文体为霞鹜文楷即时生效；切换背景为米黄即时生效并写入 `settings.json`；自定义背景保存自定义颜色到色位 1；排版面板行距滑杆/自定义页边距滑杆即时生效并写入 `settings.json`。
- 阅读时长累计与退出后进度落盘（`library.json` 中章节、偏移、进度、秒数更新）。
- 实机验证期间修复：章节跳转顶部裁切（PageStorage 隔离）；目录面板高度收缩；自定义背景保存时 Snackbar 遮挡色位（改为内联提示并限制取色方块宽度）。
- 本轮（2026-12-22）新增功能：选字菜单改为小圆角工具栏、段评、EPUB 书内链接、旧 EPUB 自动升级、章节末尾自动续读、分组文件夹、资料卡编辑与品牌信息；追加修复覆盖跨段选择、段评规则与气泡、全局深/浅切换（#262626）、空分组封面与文件夹图标位置、分页双向无缝跨章。
- 追加调试（Windows Debug + 真实书库副本，`FREAD_DATA_DIR` 指向副本）：复现旧版在选字/右键/阅读菜单叠加时出现的框架断言与 ErrorWidget 灰块；切换为 `SelectionArea` 并忽略非主按键后反复执行选区、右键、菜单切换，未再出现异常。本轮重新构建 Release 并验证真实书库中的 EPUB CSS 标签与链接；自动化测试覆盖到 67 个。
- 本轮（2026-12-23）Windows Release（`FileVersion/ProductVersion = 1.0.0.0`）使用真实书库副本（`FREAD_DATA_DIR` 指向 `C:\dev\fb_turn12`，未改正式数据）验证：打开 4.4MB、744 章真实 EPUB 时旧缓存升级到 `parserVersion=3`；滚动模式顶部显示第 15 章末尾的倒计时段落，紧接着同一屏下方显示第 16 章「第十四章 保罗绝对是你可以托付终身的人！」标题与正文，不再有「继续下滑进入下一章」断点；右侧段评图标为指定 SVG 描边气泡（左下小尖角）且数字居中；阅读设置主面板中「AI拆分 / 角色管理 / 朗读引擎」在「排版设置」下方横向排列，AI拆分可用、其余两项灰色不可用。`flutter analyze` 无问题，`flutter test` 70 个全部通过。

**受限于共享桌面环境，未做完整实机点击的部分**（代码完成，由 widget 测试覆盖逻辑）：
- 无动画/平移分页的动画观感与真实手势；widget 测试验证了翻页后进度前进。
- 搜索页实际输入/高亮的实机截图；widget 测试验证了搜索、结果展示与点击跳转。
- 书签/笔记面板的实机增删；功能已实现，未做界面自动化测试。
- Windows 上鼠标拖选的圆角横向工具栏、跨段选字、右键菜单已在 Debug 构建 + 真实 EPUB 副本上实际验证；Android 真机仍缺少设备验证（长按/拖动手柄的观感依赖平台）。
- 本轮新增功能中，EPUB 书内目录链接使用真实书内目录格式与自建 EPUB fixture 验证了解析与点击跳转；真实书库副本验证了旧内容升级。完整视觉观感（工具栏、文件夹卡片、资料卡、关于页）请以最终打开的窗口为准。

### 7.3 Android
- `flutter build apk --release` 成功（`versionName=1.0.0.0`、`versionCode=1`、包名 `com.example.fread`、应用名 `Fread`、debug 证书）；无 Android 真机/模拟器（`flutter devices`、`adb devices` 均无设备，avdmanager 无 AVD），因此没有安装运行记录。
- 包内已包含 5 个字体与实际依赖；release 使用模板 debug 签名。

---

## 8. 重新编译 / 运行 / 打包

当前机器的工具位置：
- Flutter：`C:\dev\flutter`
- JDK 17：`C:\dev\jdk17`
- Android SDK：`C:\dev\android-sdk`
- 环境脚本：`C:\dev\env.ps1`（设置 `JAVA_HOME`、`ANDROID_HOME`、`ANDROID_SDK_ROOT`、`FLUTTER_ROOT`、PATH）

```powershell
. C:\dev\env.ps1
cd C:\Users\JKH\Desktop\GIT\0Amyhub\FreadBook

flutter pub get
flutter analyze
flutter test

# 运行（调试）
flutter run -d windows

# 构建
flutter build windows --release
flutter build apk --release
```

产物：
- `build\windows\x64\runner\Release\`（整个文件夹；入口 `Fread.exe`）
- `build\app\outputs\flutter-apk\app-release.apk`

本次交付打包方式（PowerShell 示例）：

```powershell
$dist = 'dist\Fread-Windows-x64'
Remove-Item $dist -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item 'build\windows\x64\runner\Release' $dist -Recurse
Compress-Archive -Path $dist -DestinationPath 'dist\Fread-Windows-x64.zip' -Force
Copy-Item 'build\app\outputs\flutter-apk\app-release.apk' 'dist\Fread-v1.0.0.0-android.apk' -Force
```

### 隔离测试数据目录
开发/验收时避免动到正式书库：
```powershell
$env:FREAD_DATA_DIR = 'C:\dev\fbtest_data'
& 'build\windows\x64\runner\Release\Fread.exe'
```
不设置该变量时使用正式目录 `%APPDATA%\NovelReader\FreadBook`。

---

## 9. 已知问题与限制

1. **Android 未实机验证**：仅构建通过，输入法弹出、系统文件选择器、通知栏/电池、系统返回手势、分享等平台行为未在真机上验证；建议交接后用真机跑一遍核心流程。
2. **Android 发布签名**：`android/app/build.gradle.kts` 的 release 仍使用 template 的 debug 签名，可安装但不适合上架；正式发布前请生成 keystore 并配置 `signingConfigs.release`。
3. **分页排版跨平台差异**：分页高度依赖字体度量；同一本书在 Windows/Android 的每页字数可能略有不同。这是按平台字体分别测量的正常结果。
4. **EPUB 支持边界**：支持无 DRM 的标准 EPUB2/EPUB3、嵌套目录/分卷、书内文档与锚点链接、外部 http/https/mailto/tel 链接、图片/SVG 图片、ruby、表格语义、常用 CSS 选择器/层叠/盒子样式与行内美化，以及 EPUBCFI 解析/生成/定位；复杂布局（flex/grid/float/固定定位）、伪元素生成内容、@font-face、媒体覆盖（SMIL）、脚本、音视频和 DRM 加密内容不支持，会退化为线性文字排版或无法打开（见 README 的 EPUB 支持范围）。
5. **TXT 编码识别**：按 BOM 与字节启发式判断，罕见编码或混合编码文件可能识别错误；可先转 UTF-8 再导入。
6. **目录与章节**：文本内容按正则/规则识别卷和章，异常标题格式可能识别不理想；无目录 EPUB 可用“智能识别”兜底；TXT 无章节时按约 3000 字自动分段。
7. **备份局限**：导出的 JSON 不含书籍正文/封面/头像；恢复阅读设置时不会覆盖头像；自动备份只在本机保留最近 5 份。
8. **Windows 打包**：无安装程序、无代码签名；首次运行可能出现 SmartScreen 提示；未做单实例限制。
9. **字体导入**：不支持用户导入字体；仅系统字体 + 3 个中文字体 + 2 个英文字体。
10. **语言**：仅简体中文，没有多语言切换。
11. **书源 / 云同步 / TTS**：未实现，只有入口占位/数据结构（见第 3 节）。
12. **无文件关联**：双击 TXT/EPUB 不会自动用本应用打开；请通过书架右上角导入。
13. **test 中真实 I/O 与 FakeAsync**：后续添加界面测试时注意第 6 节的约定，否则会出现测试挂起（测试框架等待真实 I/O）或 `pumpAndSettle` 超时。
14. **旧 EPUB 缓存升级**：只有新解析结果的章节数量与标题序列完全一致时才会自动替换；如果旧缓存与当前解析差异较大，会保留旧内容，需要重新导入该 EPUB 才能获得新 CSS/CFI/链接能力。
15. **段评定位**：段评绑定到章节 + 段落起始字符偏移 + 原文；重新分章或更换文件后，旧段评可能定位偏移；备份文件里只按段评 id 去重合并。

---

## 10. Git 提交说明

仓库已初始化，首次提交前设置了仅本仓库生效的提交身份，未改全局 Git 配置。提交按以下阶段组织（以 `git log --oneline` 为准）：

1. `chore: 初始化 Flutter 工程与 Windows/Android 平台配置`
2. `feat(core): 主题设计、数据模型、本地存储与书库服务`
3. `feat(parser): 实现 TXT/EPUB 解析、分页与全文搜索`
4. `feat(reader): 实现阅读页、目录搜索、书签笔记与选字菜单`
5. `feat(bookshelf): 实现书架网格、导入流程、详情与分组`
6. `feat(settings): 实现设定、主题、阅读偏好与数据管理`
7. `test: 补充解析、备份、分页、搜索与界面流程测试`
8. `docs: 补充 README、HANDOVER、示例文件与生成脚本`
9. `feat: 完善 EPUB 书内链接与阅读体验（段评、分组文件夹、Fread 品牌）`
10. `docs: 更新 Fread 品牌、功能说明与测试记录`
11. `fix: 修复选字与段评、灰块、全局深浅色和分页跨章连续翻页`
12. `feat: 重命名 Fread、完善 EPUB CSS/HTML/SVG/CFI 与阅读设置入口`（已推送至 https://github.com/FSYL001/FReadBook）
13. `feat: 真无缝跨章翻页、指定段评气泡、关于页 GitHub 与 1.0.0.0`（本轮，推送 `master` 与标签 `v1.0.0.0`）

被 Git 忽略的内容：`build/`、`dist/`、`.dart_tool/`、`.idea/`、`*.iml`、`.flutter-plugins-dependencies` 等（见 `.gitignore`）。
