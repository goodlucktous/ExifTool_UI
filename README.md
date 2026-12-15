# ExifTool 批量工具

一个基于 [ExifTool](https://exiftool.org) 的跨平台（Windows / Linux）图形界面工具，用于批量查看和修改照片、视频等文件的元数据。所有写入都**先预览、再执行、最后回读核对**；每次操作都记录下完整 ExifTool 命令和输出，方便对照学习命令行写法。

## 功能

- **文件列表**：打开文件夹（可选含子文件夹）或添加文件，支持拖放；筛选框支持 `*` `?` 通配符（如 `IMG_*.jpg; DSC_*.jpg`），点表头排序；单击、Ctrl+点击、Shift+点击多选，Ctrl+A 全选；上下箭头逐个切换文件（当前文件有高亮边框），Home/End 跳到第一个/最后一个文件，左右箭头左右滚动列；按 Enter 或空格切换当前文件的选中状态；可以用鼠标拖选列表里的文字，右键菜单“复制”复制选中的内容，没有拖选时则复制右键所在单元格的整条信息（如完整文件名、拍摄时间）。**右侧所有操作只作用于已选中的文件**。
- **预览**：显示所选文件的图片（JPEG/PNG/GIF/WebP/BMP 直接显示；RAW/HEIF 等可提取文件内嵌的预览图显示）；按方向标签自动转正。
- **元数据**：列出所选文件的全部标签，按组归类、可搜索、可一键复制。
- **日期与时间**：
  - 设置为指定的日期时间（对应 `-AllDates=…`，可选同时写 OffsetTime）
  - 文件时间跟随拍摄时间（`-FileCreateDate<DateTimeOriginal`、`-FileModifyDate<DateTimeOriginal`）
  - 日期和文件时间一起设置
  - 平移日期（按日历计算每个文件，月末不会错）
  - 按顺序递增时间（对应 `filesequence` 写法；可按列表顺序、拍摄时间或文件名编号）
  - 日期取自文件修改时间 / 取自文件名
  - 可分别选择写拍摄时间 / 创建时间 / 修改时间（三个一起相当于 `-AllDates`）
- **重命名**：两种模式共用目标文件夹、预览和撤销。按日期重命名（`-FileName<DateTimeOriginal -d …`）可用拍摄时间、文件时间等做来源，常用格式的菜单里示例文件名按列表里当前的文件实时算出；自定义重命名用你输入的字符做文件名开头，后面固定加上 `%%-c.%%e`（重名自动加 `-1`、`-2`，并保留原扩展名，实际命令写成 `%-c.%e`）。两种模式都先由 ExifTool 试算新文件名并预览，确认后才执行；目标文件夹可选；支持撤销上次重命名（仅本次运行期间）。
- **编辑标签**：作者、版权、关键词、标题、描述、评分等常用标签的表单，可改为删除；其余标签用 `标签名=值` 行写（支持组名，如 `XMP-dc:Title`）。中文写进 IPTC 时自动带上 UTF-8 字符集标记，不会变成问号。
- **清除与复制**：清除元数据（保留方向 / 拍摄信息 / 色彩配置 / XMP / IPTC 可勾选，可只删 GPS）；从参考文件复制元数据（全部 / 不含位置 / 只有位置）；恢复或删除 `_original` 备份。
- **导出**：列表（Excel 表格）、全部元数据（CSV / JSON / 分组文本），UTF-8 带 BOM，Excel 打开不乱码。
- **缩略图与位置**：提取内嵌缩略图 / 预览图为 JPEG；写入或清除 GPS 经纬度、海拔。
- **写入方式**：默认保留 `<文件名>_original` 备份，可切换为直接覆盖（`-overwrite_original`）；可选写后保留文件修改时间（`-P`）。
- **其他**：日志面板（每条命令与完整输出）、深浅色主题、设置（ExifTool 路径、默认写入方式、默认重命名格式等）。

## 准备

1. 安装 [Flutter](https://docs.flutter.dev/get-started/install)（需要支持对应桌面平台）。
2. Windows 还需要 Visual Studio（含 C++ 桌面开发负载）；Linux 需要 `libgtk-3-dev`、`ninja-build`、`pkg-config`。
3. ExifTool 的来源（按顺序查找，找到第一个能运行的就停）：
   - 设置对话框里指定的路径；
   - 程序旁边的 `exiftool\exiftool.exe`（Windows，随附方式）；
   - 程序旁边的 `exiftool-src/`（ExifTool 源码树，通过 `perl` 运行）；
   - 系统 PATH 里的 `exiftool`。

项目自带的 `exiftool\` 文件夹已经包含一份 Windows 版 ExifTool，开发时直接能找到。

## 在 Windows 上

```bat
rem 开发运行（带日志）
tool\run_windows.bat

rem 构建发行版到 dist\exiftool_ui（连同随附的 exiftool），整个文件夹即可分发
tool\build_windows.bat
```

如果 `flutter` 不在 PATH，先 `set FLUTTER=D:\develop\flutter\bin\flutter.bat`。

也可以把文件或文件夹拖到程序图标上，程序会直接打开它们；或在命令行带参数启动：`exiftool_ui.exe D:\照片`。

发行版启动后若出现白屏且一直不消失，可先正常启动一次程序，再用环境变量重启排查：

```bat
set EXIFTOOL_UI_STARTUP_LOG=1
exiftool_ui.exe
```

然后把 `%TEMP%\exiftool_ui_startup.log` 的内容反馈给开发者（它记录了启动每一步的时间，出错时还有异常堆栈）。

## 在 Linux 上

**注意：以下 Linux 内容尚未经过实际机器验证，首次使用请先按下面的清单核对。**

```bash
tool/build_linux.sh     # 构建发行版到 dist/exiftool_ui
tool/run_linux.sh       # 从源码运行
```

ExifTool 一般用包管理器安装（如 `sudo apt install libimage-exiftool-perl`），程序会在 PATH 里找到它；要随程序分发的话，把 ExifTool 源码树复制到程序旁边命名成 `exiftool-src/` 并确保装了 `perl`。

### Linux 首次验证清单

- [ ] `flutter doctor` 中 Linux desktop 一项为启用，GTK 3 / ninja / pkg-config 齐全
- [ ] `tool/build_linux.sh` 能构建出 `dist/exiftool_ui/exiftool_ui`
- [ ] 启动后状态栏左侧显示 ExifTool 及版本号；找不到时显示“没有可用的 ExifTool”和“去设置”
- [ ] 打开一个含中文文件名的文件夹，列表正常显示
- [ ] 选几个文件 → 设置日期 → 预览 → 执行 → 列表中的日期更新
- [ ] 文件时间跟随拍摄时间：预览里注明“Linux 不能设置文件创建时间，只改修改时间”
- [ ] 按日期重命名 → 执行 → 撤销，文件名恢复
- [ ] 中文关键词写入 IPTC 后回读不是 `??`
- [ ] 清除元数据后照片方向不歪
- [ ] 导出 CSV 用 LibreOffice Calc 打开中文不乱码
- [ ] 提取 RAW/HEIF 的内嵌缩略图成功
- [ ] 写入 GPS 后地图软件能识别
- [ ] 窗口拉小到 1024×680 时布局不重叠、操作仍可达

### 与 Windows 的差异

- 文件**创建时间**在 Linux 上无法设置（ExifTool 平台限制），相关操作会在预览里注明并跳过创建时间。
- 备份文件、参数文件等临时文件的位置遵守 Linux 惯例；其余行为一致。

## 开发

```bash
flutter analyze lib test tool   # 静态检查
flutter test                    # 全部测试（需要项目里的 exiftool\exiftool.exe，或 PATH 里有 exiftool）
```

测试结构：`test/core`（日期、解析、通配符）、`test/ops`（各操作的命令与预览）、`test/integration`（对真实 ExifTool 的端到端）、`test/state`（应用模型）、`test/ui`（窗口级交互）。`test/ui/screenshots_test.dart` 在设置 `EXIFTOOL_UI_SCREENSHOTS` 时把窗口渲染成 PNG（平时自动跳过）：

```bat
set EXIFTOOL_UI_SCREENSHOTS=build\screenshots
flutter test test/ui/screenshots_test.dart
```

`tool/exif.dart` 用和应用完全相同的方式（UTF-8 参数文件）直接调用 ExifTool，用于核对行为：

```bat
dart run tool\exif.dart -ver
```

`tool/capture_window.ps1` 只截取指定进程的窗口（不截整个桌面），用于无人值守的界面检查。

## 已知限制

- 重命名的撤销只在本次运行期间有效，关闭程序后不能再撤销（预览和执行后的提示里都有说明）。
- RAW/HEIF/视频文件的预览图来自文件内嵌的预览，少数没有内嵌图的文件显示“无法显示”。
- 仅大小写不同的新文件名在 Windows 上会被 ExifTool 加序号，预览里会提前说明。
- 平移日期是按每个文件的日历逐个计算后写入（命令行里 ExifTool 自己的 `+=` 平移只对一条命令的第一个文件按日历算），预览里会注明。
