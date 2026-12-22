/// The English text of everything the window says, keyed by the Chinese
/// text in the code.
///
/// A text that is not here is shown in Chinese. Placeholders such as `{name}`
/// are kept as they are; [tr] fills them in after the lookup.
const Map<String, String> english = {
  // core/command.dart
  'ExifTool 的参数文件按行存放参数，参数中不能有换行：{argument}':
      'ExifTool reads its argument file line by line, so an argument cannot contain a line break: {argument}',
  '…（共 {n} 个文件）': '…({n} files)',
  // core/errors.dart
  '参数错误': 'Invalid argument',
  // core/exiftool.dart
  'ExifTool 返回的内容不是有效的 JSON（{error}）：\n{output}':
      'ExifTool returned something that is not valid JSON ({error}):\n{output}',
  'ExifTool 返回的 JSON 不是列表：{output}': 'ExifTool returned JSON that is not a list: {output}',
  // core/exiftool_locator.dart
  '设置中指定的路径：{path}': 'Path from the settings: {path}',
  '程序目录随附：{path}': 'Shipped next to the program: {path}',
  '程序目录随附的源码（通过 Perl 运行）：{path}': 'Sources shipped next to the program (run through Perl): {path}',
  '系统 PATH 中的 ExifTool：{path}': 'ExifTool on the system PATH: {path}',
  '系统 PATH 中的 ExifTool（通过 Perl 运行）：{path}': 'ExifTool on the system PATH (run through Perl): {path}',
  // core/file_service.dart
  '文件路径包含换行，无法交给 ExifTool': 'The path contains a line break and cannot be given to ExifTool',
  'ExifTool 没有返回这个文件的信息': 'ExifTool returned no information for this file',
  // core/model/log_entry.dart
  '退出代码 {code}，用时 {ms} 毫秒': 'Exit code {code}, {ms} ms',
  // core/output_parser.dart
  '错误': 'Error',
  '警告': 'Warning',
  // core/process_runner.dart
  '无法启动 {command}：{error}': 'Could not start {command}: {error}',
  '无法启动 ExifTool：{error}': 'Could not start ExifTool: {error}',
  // main.dart
  'ExifTool 批量工具': 'ExifTool Batch Tool',
  // ops/backup_ops.dart
  '恢复备份': 'Restore backups',
  '备份': 'Backup',
  '有备份': 'Has backup',
  '用备份替换当前文件': 'Replace the current file with the backup',
  '没有备份': 'No backup',
  '跳过：这个文件没有 _original 备份': 'Skipped: this file has no _original backup',
  '恢复后，文件会回到第一次被修改之前的状态，之后做的所有修改都会丢失。':
      'After restoring, the file is as it was before the first change; every change made since is lost.',
  '删除备份': 'Delete backups',
  '删除备份文件': 'Delete the backup file',
  '删除备份后，之前的修改就无法再撤销了。': 'Once the backup is deleted, the earlier changes can no longer be undone.',
  // ops/date_ops.dart
  '拍摄时间': 'Date taken',
  'EXIF 创建时间': 'EXIF created',
  'EXIF 修改时间': 'EXIF modified',
  '文件修改时间': 'File modified',
  '文件创建时间': 'File created',
  '（无）': '(none)',
  '跳过：当前系统不能设置文件创建时间': 'Skipped: this system cannot set the file creation time',
  '设置日期时间': 'Set date and time',
  '文件时间': 'File time',
  '跳过：文件没有{date}': 'Skipped: the file has no {date}',
  '文件创建/修改时间与{date}同步': 'File created/modified time follows {date}',
  '文件时间同步': 'Sync file times',
  '跳过：读不到文件的修改时间': 'Skipped: cannot read the file modified time',
  '拍摄、创建、修改时间': 'Date taken, created, modified',
  '{date}（取自文件修改时间）': '{date} (from the file modified time)',
  '日期取自文件修改时间': 'Date from the file modified time',
  '日期': 'Date',
  '跳过：文件没有可平移的日期': 'Skipped: the file has no date to shift',
  '跳过：平移后的日期超出了可写入的年份范围（1–9999）':
      'Skipped: the shifted date falls outside the writable years (1–9999)',
  '平移日期': 'Shift dates',
  '上面的平移命令相当于对每个文件各执行一次。ExifTool 自己的平移只对一条命令里的第一个文件'
          '按日历计算，其余文件只加减同样的秒数；这里给每个文件分别算出新日期再写入，月末也不会出错。':
      'The commands above amount to running one command per file. ExifTool shifts only the first file '
          'of a command by the calendar and adds the same number of seconds to the rest; here every file '
          'gets its own new date, so the end of a month works too.',
  '跳过：第 {n} 个文件的时间超出了可写入的年份范围':
      'Skipped: the time of file {n} falls outside the writable years',
  '日期（第 {n} 个）': 'Date (file {n})',
  '按顺序递增时间': 'Increase times in order',
  '-{tags}=…（第 1 个为 {start}，每个递增 {step} 秒）': '-{tags}=… (first {start}, +{step} s each)',
  '跳过：文件名里没有可识别的日期': 'Skipped: no recognizable date in the file name',
  '日期取自文件名': 'Date from the file name',
  '-{tags}=…（每个文件的日期各不相同）': '-{tags}=… (a different date per file)',
  '移除损坏的缩略图后重试': 'Retry after removing the broken thumbnail',
  // ops/export_op.dart
  'CSV 表格（可用 Excel 打开）': 'CSV table (opens in Excel)',
  '分组的文本': 'Grouped text',
  '导出 {format}': 'Export {format}',
  '…（共 {n} 个标签）': '…({n} tags)',
  // ops/extract_op.dart
  '缩略图': 'thumbnail',
  '预览图': 'preview',
  '和': ' and ',
  '提取{what}': 'Extract {what}',
  '没有内嵌{what}的文件会在结果里标为“没有可提取的图片”。':
      'Files without an embedded {what} are marked "no image to extract" in the result.',
  // ops/gps_ops.dart
  '纬度必须在 -90 到 90 之间': 'Latitude must be between -90 and 90',
  '经度必须在 -180 到 180 之间': 'Longitude must be between -180 and 180',
  '海拔必须是 -100000 到 100000 之间的米数': 'Altitude must be a number of metres between -100000 and 100000',
  '{lat}° {ns}, {lon}° {ew}': '{lat}° {ns}, {lon}° {ew}',
  '南纬': 'S',
  '北纬': 'N',
  '西经': 'W',
  '东经': 'E',
  '，海拔 {alt} 米': ', altitude {alt} m',
  '写入位置': 'Write location',
  '位置': 'Location',
  '（见执行结果）': '(see the result)',
  '清除位置': 'Clear location',
  '删除': 'Delete',
  // ops/rename_op.dart
  '预览重命名': 'Preview rename',
  '命名方式': 'Naming method',
  '按日期重命名': 'Rename by date',
  '自定义重命名': 'Rename with custom text',
  '没有生成新的文件名': 'no new file name was produced',
  '新文件名为空': 'the new file name is empty',
  '无法运行 ExifTool：{error}': 'Could not run ExifTool: {error}',
  '文件名': 'File name',
  '跳过：{reason}': 'Skipped: {reason}',
  '没有{date}': 'no {date}',
  '；': '; ',
  '跳过：文件名已经符合这个格式': 'Skipped: the file name already matches this format',
  '有 {n} 组文件的新名字只在字母大小写上不同，Windows 不区分大小写，'
          '实际改名时 ExifTool 会给它们加上序号。改名后的结果里会列出真正的文件名。':
      'In {n} groups the new names differ only in letter case. Windows is case-insensitive, so ExifTool '
          'adds a number when it actually renames; the result lists the real names.',
  '撤销重命名': 'Undo rename',
  '原来的名字': 'the original name',
  '把这次改名涉及的 {n} 个文件改回原来的名字。':
      'Rename the {n} files touched by the last rename back to their original names.',
  '文件里没有{date}': 'The file has no {date}',
  '文件名已经符合这个格式': 'the file name already matches this format',
  '无法创建目标文件夹': 'cannot create the target folder',
  '请填写文件名格式': 'Enter a file name format',
  '文件名格式不能包含换行': 'The file name format cannot contain line breaks',
  '文件名格式里不要带路径，目标位置请填在“目标文件夹”里':
      'Keep paths out of the file name format; put the target in "Target folder" instead',
  '文件名格式里需要有日期代码，例如 %Y%m%d': 'The format needs a date code, for example %Y%m%d',
  '文件名格式末尾通常要有 %%e 来保留扩展名': 'The format usually ends with %%e to keep the extension',
  // ops/runner.dart
  '完成': 'done',
  '完成，有警告': 'done with warnings',
  '内嵌缩略图已损坏，无法读取，已移除后写入':
      'The embedded thumbnail was broken and could not be read; it was removed and the file was written',
  '未生效': 'not applied',
  '失败': 'failed',
  '没有可提取的图片': 'no image to extract',
  '已重命名': 'renamed',
  '已跳过': 'skipped',
  '，': ', ',
  '{n} 个{status}': '{n} {status}',
  '没有处理任何文件': 'No files were processed',
  '{label}：{text}': '{label}: {text}',
  'ExifTool 运行超时，已停止': 'ExifTool timed out and was stopped',
  '不需要处理': 'nothing to do',
  '{tag}应为 {expected}，实际为 {actual}': '{tag} should be {expected}, but is {actual}',
  '与预期不一致：{details}': 'Does not match the preview: {details}',
  '文件名与预览不同，实际为 {name}': 'The file name differs from the preview; it is {name}',
  '文件没有被重命名': 'The file was not renamed',
  '重命名后的文件状态不符合预期（{path}）': 'The renamed file is not in the expected state ({path})',
  '备份文件仍然存在': 'The backup file is still there',
  '文件里没有内嵌的图片': 'The file has no embedded image',
  // ops/strip_copy_ops.dart
  '保留': 'Keep',
  '照片方向': 'Photo orientation',
  '拍摄信息（不含位置）': 'Shooting information (without location)',
  '拍摄信息': 'Shooting information',
  '色彩配置': 'Colour profile',
  '清除元数据': 'Remove metadata',
  '所选文件的元数据会被全部删除，文件内容不变。':
      'All metadata of the selected files is removed; the file content is unchanged.',
  '除 {kept} 以外的元数据会被删除，文件内容不变。':
      'All metadata except {kept} is removed; the file content is unchanged.',
  '、': ', ',
  '复制全部元数据': 'Copy all metadata',
  '复制元数据（不含位置）': 'Copy metadata (without location)',
  '只复制位置信息': 'Copy only the location',
  '复制元数据': 'Copy metadata',
  '参考文件：{path}': 'Reference file: {path}',
  // ops/tag_ops.dart
  '标签名只能用字母、数字、下划线、连字符和冒号：{tag}':
      'A tag name may only contain letters, digits, underscores, hyphens and colons: {tag}',
  '编辑标签': 'Edit tags',
  'IPTC 里的关键词等含中文时，会一并写入 IPTC 字符集标记（UTF-8），其他软件才能正确读出。':
      'When IPTC keywords contain non-ASCII text, the IPTC character set marker (UTF-8) is written too, '
          'so other programs read it correctly.',
  '作者': 'Artist',
  '版权': 'Copyright',
  '关键词': 'Keywords',
  '标题': 'Title',
  '描述': 'Description',
  '评分必须是 0 到 5 之间的整数': 'The rating must be a whole number from 0 to 5',
  '第 {n} 行不是“标签名=值”的形式：{line}': 'Line {n} is not "tag=value": {line}',
  '第 {n} 行：{error}': 'Line {n}: {error}',
  // ops/verify.dart
  '纬度': 'Latitude',
  '经度': 'Longitude',
  '海拔': 'Altitude',
  // ops/write_options.dart
  '保留备份（生成 _original 文件）': 'Keep a backup (creates _original files)',
  '不备份，直接覆盖原文件': 'No backup, overwrite the original file',
  // state/app_model.dart
  '文件夹': 'Folder',
  '尺寸': 'Dimensions',
  '相机': 'Camera',
  '大小': 'Size',
  '没有找到 ExifTool。可以把 exiftool.exe 和 exiftool_files 文件夹放到程序旁边，'
          '或在“设置”里指定 exiftool.exe 的位置。':
      'ExifTool was not found. Put exiftool.exe and the exiftool_files folder next to the program, '
          'or set the location of exiftool.exe in Settings.',
  '设置里指定的 ExifTool 无法运行：{path}': 'The ExifTool named in the settings does not run: {path}',
  '{where}（版本 {version}）': '{where} (version {version})',
  '读取 {name}': 'Reading {name}',
  '读取文件': 'Reading files',
  '刷新': 'Refresh',
  '上一个操作还没有结束，请稍候': 'The previous operation is still running; please wait',
  'ExifTool 不可用': 'ExifTool is not available',
  '{label}失败：{error}': '{label} failed: {error}',
  // ui/action_panel.dart
  '重命名': 'Rename',
  '标签': 'Tags',
  '清除/复制': 'Remove/Copy',
  '导出': 'Export',
  '位置/缩略图': 'Location/Thumbnails',
  '还没有选中文件。先在左边列表里选择，这里的操作只作用于选中的文件。':
      'No files are selected. Pick some in the list on the left; these actions apply only to the selected files.',
  '下面的操作作用于已选的 {n} 个文件{hidden}': 'The actions below apply to the {n} selected files{hidden}',
  '（另有 {n} 个已选文件被筛选隐藏，不参与）':
      ' ({n} selected files are hidden by the filter and left out)',
  '全选': 'Select all',
  '选中全部 {n} 个文件？': 'Select all {n} files?',
  '接下来的操作会作用于每一个文件。写入前仍会显示变更预览，可以再检查一遍。':
      'The next actions apply to every file. The change preview still appears before anything is written, '
          'so you can check again.',
  '取消': 'Cancel',
  // ui/actions/date_section.dart
  '设置为指定的日期时间': 'Set to a date and time',
  '文件创建/修改时间跟随拍摄时间': 'File created/modified time follows the date taken',
  '日期和文件时间一起设置': 'Set the dates and the file times together',
  '把所选的日期标签改成一个值。': 'Set the chosen date tags to one value.',
  '把文件的创建时间、修改时间改成与所选日期一致，整理照片时最常用。':
      'Make the file creation and modification times match the chosen date; the most common step when tidying photos.',
  '一次写入日期标签和文件的修改、创建时间，全部是同一个值。':
      'Write the date tags and the file modified and created times in one go, all the same value.',
  '把已有的日期整体往前或往后挪，例如“往后 1 个月 2 天”。每个月按日历算，月末也对。':
      'Move the existing dates forward or back, for example "forward 1 month 2 days". '
          'Months are counted on the calendar, so month ends work too.',
  '第 1 个文件用起始时间，之后每个文件加一个步长，例如连拍每个加 10 秒。':
      'The first file gets the start time, each following one adds a step, e.g. 10 seconds for a burst.',
  '文件没有拍摄时间、但文件时间是对的：把它写进日期标签。':
      'The file has no date taken but its file times are right: write those into the date tags.',
  '文件名里有日期时（如 IMG_20240115_103000.jpg），把它写进日期标签。':
      'When the file name holds a date (like IMG_20240115_103000.jpg), write it into the date tags.',
  '{label} 要填一个不小于 0 的整数': '{label} must be a whole number of at least 0',
  '请先在列表里选择文件': 'Select files in the list first',
  '至少选一个要写入的日期': 'Choose at least one date to write',
  '日期和时间认不出来，请写成 2024-01-15 10:30:00 这样的形式':
      'That date and time cannot be read; write it like 2024-01-15 10:30:00',
  '年': 'years',
  '月': 'months',
  '天': 'days',
  '小时': 'hours',
  '分钟': 'minutes',
  '秒': 'seconds',
  '请填写要平移多少': 'Enter how far to shift',
  '起始时间认不出来，请写成 2024-01-15 10:30:00 这样的形式':
      'The start time cannot be read; write it like 2024-01-15 10:30:00',
  '递增的秒数要填一个整数，可以是负数': 'The step in seconds must be a whole number; it may be negative',
  '要做什么': 'What to do',
  '参数': 'Options',
  '预览变更…': 'Preview changes…',
  '预览会列出每个文件从什么变成什么；确认之后才真正写入，写完再回读核对。':
      'The preview lists what every file changes from and to; nothing is written until you confirm, '
          'and the tags are read back afterwards.',
  '改为': 'Set to',
  '现在': 'Now',
  '历史': 'History',
  '暂无历史记录': 'No history yet',
  '清除': 'Clear',
  '同时写入时区偏移（OffsetTime）': 'Also write the time zone offset (OffsetTime)',
  '只写日期不写时间时，时间部分按 00:00:00。': 'A date without a time is written with 00:00:00.',
  '全部改为': 'Set all to',
  'Linux 不能设置文件的创建时间，那里只改修改时间，预览里会注明。':
      'Linux cannot set a file creation time; there only the modification time changes, and the preview says so.',
  '跟随哪个': 'Follow',
  '没有这个日期的文件会被跳过，不会改动。': 'Files without that date are skipped and left alone.',
  '往后（+）': 'Forward (+)',
  '往前（−）': 'Back (−)',
  '分': 'min',
  '各项分别相加：1 月 31 日往后 1 个月是 3 月 2 日，再过 1 天是 3 月 3 日。\n'
          '每个文件的新日期都按日历单独计算；时区和毫秒部分保持不变。':
      'Each field is added on its own: 31 January plus 1 month is 2 March, plus 1 day is 3 March.\n'
          'Every file gets its own calendar date; the time zone and milliseconds stay as they are.',
  '第 1 个文件的时间': 'Time of the first file',
  '每个递增（秒）': 'Step (seconds)',
  '顺序': 'Order',
  '列表里的顺序': 'List order',
  '按拍摄时间': 'By date taken',
  '按文件名': 'By file name',
  '相当于命令行里让时间按文件序号递增的写法，\n这里直接给每个文件算出目标时间再写入。步长可以是负数。':
      'This is the command-line trick that increases times by file sequence,\n'
          'but here each file gets its target time worked out and written. The step may be negative.',
  '所选文件的三个日期标签都改为各自的文件修改时间。':
      'All three date tags of each selected file become its file modified time.',
  '认不出的文件名会被跳过，预览里会列出原因。\n支持 20240115、2024-01-15、2024_01_15，后面可跟时分秒。':
      'Files whose names cannot be read are skipped and the preview says why.\n'
          '20240115, 2024-01-15 and 2024_01_15 are understood, optionally followed by a time.',
  '三个一起改相当于命令行里的 -AllDates。': 'Changing all three is the same as -AllDates on the command line.',
  '写哪些日期': 'Which dates',
  // ui/actions/export_section.dart
  '列表（Excel 表格）': 'List (Excel table)',
  '全部元数据（Excel 表格）': 'All metadata (Excel table)',
  '全部元数据（JSON）': 'All metadata (JSON)',
  '全部元数据（分组文本）': 'All metadata (grouped text)',
  '文件名、文件夹、各个日期、尺寸、相机、大小：和左边列表一样，适合整理台账':
      'File name, folder, the dates, dimensions, camera, size: the columns of the list, handy for an inventory',
  '每个标签一列，文件之间不同的标签会并排出现':
      'One column per tag; tags that differ between files sit side by side',
  '每个文件一个对象，标签按组归类，适合再导入其他程序':
      'One object per file with tags grouped by family, good for importing elsewhere',
  '和人读起来一样：按组分行，一个标签一行': 'Like reading it by eye: a line per group, a line per tag',
  '列表里没有文件': 'The list is empty',
  '元数据_{kind}_{date}.{extension}': 'metadata_{kind}_{date}.{extension}',
  '列表': 'list',
  '全部': 'all',
  '已导出 {n} 个文件的元数据：{name}': 'Exported the metadata of {n} files: {name}',
  '导出元数据': 'Export metadata',
  '把文件的元数据存成一个文件。': 'Save the metadata of files into one file.',
  '导出内容': 'What to export',
  '导出哪些文件': 'Which files',
  '已选的文件': 'Selected files',
  '列表里的全部文件': 'All files in the list',
  '选择位置并导出…': 'Choose a location and export…',
  '表格和文本文件开头会带上 UTF-8 标记，这样 Excel 打开中文不会乱码。':
      'Tables and text files start with a UTF-8 marker, so Excel shows non-ASCII text correctly.',
  '{label}（{n} 个）': '{label} ({n})',
  // ui/actions/media_section.dart
  '至少选一种要提取的图片': 'Choose at least one kind of image to extract',
  '内嵌图片': 'embedded',
  '纬度和经度都要填数字，例如 39.9042 和 116.4074':
      'Latitude and longitude must both be numbers, e.g. 39.9042 and 116.4074',
  '提取内嵌的缩略图和预览图': 'Extract embedded thumbnails and previews',
  '相机在 RAW、HEIF 和 JPEG 文件里存了小图，可以把它们另存为 JPEG。':
      'Cameras store small images inside RAW, HEIF and JPEG files; they can be saved as JPEG.',
  '缩略图（小）': 'Thumbnail (small)',
  '预览图（大，多为 RAW）': 'Preview (large, mostly RAW)',
  '存到哪里': 'Save to',
  '留空：文件所在文件夹里的“内嵌图片”': 'Empty: an "embedded" folder beside the files',
  '选择文件夹': 'Choose folder',
  '文件名是“原文件名_thumb.jpg”或“_preview.jpg”；同名文件会被覆盖。\n'
          '没有内嵌图片的文件会在结果里标出来。':
      'Names are "<name>_thumb.jpg" or "_preview.jpg"; existing files are overwritten.\n'
          'Files without an embedded image are marked in the result.',
  '预览…': 'Preview…',
  '写入位置（GPS）': 'Write location (GPS)',
  '给所选文件写上经纬度，地图软件就能显示拍摄地点。':
      'Write latitude and longitude into the selected files so map software shows where they were taken.',
  '海拔（米）': 'Altitude (m)',
  '南纬、西经用负数，海拔可以留空。纬度在 −90 到 90 之间，经度在 −180 到 180 之间。':
      'Use negative numbers for south and west; altitude may stay empty. '
          'Latitude is −90 to 90, longitude −180 to 180.',
  '预览写入位置…': 'Preview location…',
  '清除位置信息…': 'Clear location…',
  // ui/actions/rename_section.dart
  '自定义字符': 'Custom characters',
  '请填写自定义字符': 'Type the custom characters',
  '自定义字符不能包含换行': 'The custom characters cannot contain a line break',
  '自定义字符里不要带路径，目标位置请填在“目标文件夹”里':
      'Do not put a path in the custom characters; use the target folder field',
  '自定义字符里的 % 会被当作格式代码，请不要写 %c、%d、%e、%f 这类组合':
      'A % in the custom characters is read as a format code; avoid combinations such as %c, %d, %e or %f',
  '自己写一段文字作为新文件名的开头，后面固定加上 %%-c.%%e':
      'Write your own text to start the new name; the fixed %%-c.%%e is added after it',
  '用拍摄时间或文件时间算出新文件名': 'Build the new name from a capture or file date',
  '例如：旅行_': 'e.g. Trip_',
  '新文件名 = 自定义字符 + %%-c.%%e：同名时按顺序加 -1、-2，%%e 保留原扩展名。\n'
      '例如：{example}':
      'The new name is the custom characters plus %%-c.%%e: a clash gets -1, -2, ... in order, '
          'and %%e keeps the extension.\nExample: {example}',
  '日期来源': 'Date source',
  '文件名格式': 'File name format',
  '常用格式': 'Common formats',
  '%Y 年　%m 月　%d 日　%H 时　%M 分　%S 秒　%%-c 重名时依次加 -1、-2　%%e 保留原扩展名\n'
      '格式以 IMG_ 开头时，视频文件会自动改用 VID_ 前缀':
      '%Y year　%m month　%d day　%H hour　%M minute　%S second　'
          '%%-c adds -1, -2 in order on a clash　%%e keeps the extension\n'
          'When the pattern starts with IMG_, videos get a VID_ prefix instead',
  '目标文件夹': 'Target folder',
  '留空：原地改名': 'Empty: rename in place',
  '填了文件夹就把文件移过去。文件夹不存在时会在执行时创建。':
      'With a folder the files are moved there; a missing folder is created when it runs.',
  '预览新文件名…': 'Preview new names…',
  '撤销上次重命名（{n} 个文件）': 'Undo the last rename ({n} files)',
  '撤销上次重命名': 'Undo the last rename',
  '先让 ExifTool 算出新名字给你看，确认后才真的改名。\n'
          '改名不会产生备份，所以提供撤销；只在本次运行期间有效，关闭程序后就不能再撤销了。':
      'ExifTool works out the new names for you first; nothing is renamed until you confirm.\n'
          'Renaming makes no backups, so there is an undo; it lasts until the program is closed.',
  // ui/actions/strip_copy_section.dart
  '请先选择一个参考文件': 'Choose a reference file first',
  '参考文件已经不存在了：{path}': 'The reference file is gone: {path}',
  '把所选文件的元数据删掉，只留下勾选的部分。照片本身的内容不变。':
      'Remove the metadata of the selected files, keeping only what is ticked. The picture itself does not change.',
  '保留照片方向': 'Keep the photo orientation',
  '去掉后，横着拍的照片在所有看图软件里都会变成躺着':
      'Without it, photos taken sideways lie down in every viewer',
  '保留拍摄信息': 'Keep the shooting information',
  '相机型号、曝光参数、拍摄时间等': 'Camera model, exposure settings, date taken',
  '同时删除位置信息': 'Also remove the location',
  '保留拍摄信息，但去掉 GPS 经纬度；分享照片前常用':
      'Keep the shooting information but drop the GPS coordinates; common before sharing',
  '保留色彩配置': 'Keep the colour profile',
  '去掉后颜色可能显示得不准，一般应保留': 'Without it colours may look wrong; usually keep it',
  '保留 XMP': 'Keep XMP',
  '编辑软件写入的信息：评分、标题、关键词等': 'What editors write: rating, title, keywords',
  '保留 IPTC': 'Keep IPTC',
  '记者、图库用的文字信息': 'The text information news desks and stock libraries use',
  '预览清除效果…': 'Preview the removal…',
  '从参考文件复制元数据': 'Copy metadata from a reference file',
  '把一个文件的元数据复制到所选文件上，所选文件原有的同名标签会被覆盖。':
      "Copy one file's metadata onto the selected files; their own tags of the same name are overwritten.",
  'exiftool -TagsFromFile 参考文件.jpg -All:All *.jpg':
      'exiftool -TagsFromFile reference.jpg -All:All *.jpg',
  '复制全部': 'Copy everything',
  '拍摄信息、时间、作者等全部标签': 'Shooting information, dates, artist and the rest',
  '复制全部，但不含位置': 'Copy everything but the location',
  '其余照搬，目标文件的位置信息会被清除': "Everything else is copied; the targets' location is removed",
  '例如把同一地点拍摄的其他照片补上经纬度':
      'For example, give other photos from the same place their coordinates',
  '还没有选参考文件': 'No reference file yet',
  '参考：{name}': 'Reference: {name}',
  '选择…': 'Choose…',
  '预览复制效果…': 'Preview the copy…',
  '写入方式为“保留备份”时，每次写入前会留一份 <文件名>_original。':
      'With "Keep a backup" a <name>_original is left before every write.',
  '恢复 {n} 个文件的备份': 'Restore the backups of {n} files',
  '删除 {n} 个备份': 'Delete {n} backups',
  '所选文件里没有带备份的。列表的“备份”列有“有”字的就是。':
      'None of the selected files has a backup. In the list, the Backup column says "Yes".',
  '恢复会用备份覆盖现在的文件；删除备份后就不能再恢复了。':
      'Restoring replaces the current file with the backup; once a backup is deleted it cannot be restored.',
  // ui/actions/tags_section.dart
  '没有要写入或删除的标签': 'There are no tags to write or delete',
  '不再删除，恢复为填写内容': 'Stop deleting; use what is typed',
  '删除这个标签（不写入内容）': 'Delete this tag (write nothing)',
  '常用标签': 'Common tags',
  '填了的会写进所选的每个文件；留空的不动。右侧按钮可以改成删除这个标签。':
      'What you fill in is written to every selected file; empty ones are left alone. '
          'The button on the right can switch to deleting the tag.',
  '多个用逗号或分号分隔': 'Separate with commas or semicolons',
  '作者 / 拍摄者': 'Artist / photographer',
  '说明文字': 'Description text',
  '评分': 'Rating',
  '不改动': 'Leave alone',
  '{n} 星  {stars}': '{n} star(s)  {stars}',
  '删除评分': 'Remove the rating',
  '其他标签': 'Other tags',
  '一行一个“标签名=值”；值留空表示删除该标签。以 # 开头的行不算。':
      'One "tag=value" per line; an empty value deletes the tag. Lines starting with # are ignored.',
  'XPComment=假期旅行\nIPTC:City=青岛\nObjectName=':
      'XPComment=Summer trip\nIPTC:City=Qingdao\nObjectName=',
  '标签名和 ExifTool 通用：Artist、Copyright、Keywords、Title、ImageDescription、XPComment…\n'
          '可以带组名，如 XMP-dc:Title、IPTC:Keywords。具体有哪些标签可以查 ExifTool 的文档。':
      "Tag names are ExifTool's: Artist, Copyright, Keywords, Title, ImageDescription, XPComment…\n"
          'A group may be given, like XMP-dc:Title or IPTC:Keywords. The ExifTool documentation lists the rest.',
  // ui/common.dart
  '日期时间': 'Date and time',
  '认不出这个日期': 'Cannot read this date',
  '从日历选择': 'Pick from a calendar',
  // ui/dialogs.dart
  '确认变更：{title}': 'Confirm the change: {title}',
  '没有需要更改的文件': 'No files need changing',
  '{n} 个文件会被更改{skipped}。': '{n} files will be changed{skipped}.',
  '，另外 {n} 项被跳过，这些文件不会被动': ', and {n} entries are skipped; those files are left alone',
  '所选文件都不需要处理：': 'None of the selected files needs work:',
  '变更': 'Changes',
  '只看被跳过的': 'Only the skipped',
  '文件': 'File',
  '项目': 'Item',
  '之前': 'Before',
  '之后': 'After',
  '执行': 'Run',
  '关闭': 'Close',
  '操作没有完成': 'The operation did not finish',
  '完成，有失败的文件': 'Finished, some files failed',
  '完成，有需要看一下的文件': 'Finished, some files need a look',
  '没有需要额外留意的文件。': 'No other files need attention.',
  '查看日志': 'View the log',
  '版本 {version}': 'Version {version}',
  '读写照片、视频等文件的元数据：改日期时间、按拍摄日期改名、'
          '编辑标签、清除或复制元数据、写入位置、提取内嵌缩略图。\n'
          '所有写入都先预览、再执行、最后回读核对。':
      'Read and write metadata of photos and videos: change dates and times, rename by date taken, '
          'edit tags, remove or copy metadata, write a location, extract embedded thumbnails.\n'
          'Every write is previewed, then run, then read back and checked.',
  '使用的 ExifTool：{where}': 'ExifTool in use: {where}',
  '没有找到': 'not found',
  '本软件作者：BrightOcean。本软件是免费软件，按现状提供，使用中造成的任何损失由使用者自行承担。':
      'Author of this program: BrightOcean. This is free software, provided as is; '
          'any loss caused by its use is borne by the user.',
  '元数据的读写由 ExifTool 完成，ExifTool 由 Phil Harvey 开发。':
      'The metadata is read and written by ExifTool, by Phil Harvey.',
  '怎么用': 'How to use it',
  '1. 打开一个文件夹，或把文件拖进窗口。\n'
          '2. 用筛选框缩小范围（支持 * 和 ?，例如 IMG_*.jpg），点表头排序。\n'
          '3. 选文件：单击选中一个，Ctrl+点击加减，Shift+点击选一段，Ctrl+A 全选；'
          '上下箭头逐个切换当前文件，Home/End 跳到第一个/最后一个文件，左右箭头滚动列；按 Enter 或空格切换当前文件的选中状态。\n'
          '   列表里的文字可以拖选，右键“复制”复制选中的内容；没有拖选时，'
          '复制右键所在单元格的整条信息（文件名、时间等）。\n'
          '4. 在右侧“操作”里选一项，填好参数，点“预览变更”。\n'
          '5. 看清楚每个文件会从什么变成什么，再点“执行”。\n\n'
          '写入方式在工具栏上：默认每次写入都留一份 <文件名>_original 备份，'
          '需要时可以在“清除/复制”里恢复或删除备份。\n'
          '重命名之后，本次运行期间可以撤销。\n'
          '下方“日志”记下了每一条 ExifTool 命令和输出，可以对照学习命令行的写法。':
      '1. Open a folder, or drag files into the window.\n'
          '2. Narrow the list with the filter box (* and ? work, e.g. IMG_*.jpg) and click a header to sort.\n'
          '3. Select files: click one, Ctrl+click to add or remove, Shift+click for a range, Ctrl+A for all; '
          'Up/Down move the current file, Home/End jump to the first/last file, '
          'Left/Right scroll the columns; '
          'Enter or Space toggles the current file\'s checked state.\n'
          '   Drag over the text to select it and right-click "Copy"; without a selection it copies the whole '
          'cell under the mouse (file name, date and so on).\n'
          '4. Choose an action under "Actions" on the right, fill in the options and click "Preview changes".\n'
          '5. Check what each file changes from and to, then click "Run".\n\n'
          'How writes are done is on the toolbar: by default every write leaves a <name>_original backup, '
          'and "Remove/Copy" can restore or delete backups.\n'
          'A rename can be undone until the program is closed.\n'
          'The log below records every ExifTool command and its output, so you can learn the command-line form.',
  // ui/file_table.dart
  'EXIF 里的拍摄时间（DateTimeOriginal）': 'The date taken in EXIF (DateTimeOriginal)',
  'EXIF 里的创建时间（CreateDate），由相机或软件写入':
      'The creation date in EXIF (CreateDate), written by the camera or software',
  'EXIF 里的修改时间（ModifyDate）': 'The modification date in EXIF (ModifyDate)',
  '文件系统里的创建时间（FileCreateDate）': 'The creation time in the file system (FileCreateDate)',
  '文件系统里的修改时间（FileModifyDate）': 'The modification time in the file system (FileModifyDate)',
  '有': 'Yes',
  '旁边有 <文件名>_original 备份，可以恢复': 'A <name>_original backup sits beside it and can be restored',
  '松开，把它们加到列表里': 'Drop them to add them to the list',
  '列表是空的': 'The list is empty',
  '打开一个文件夹、添加文件，或者把它们拖到这里。\n之后可以筛选、多选，再对选中的文件批量操作。':
      'Open a folder, add files, or drag them here.\n'
          'Then filter, select several and act on the selection in one go.',
  '打开文件夹': 'Open folder',
  '添加文件': 'Add files',
  '全选 / 取消全选': 'Select all / deselect all',
  '按{column}排序': 'Sort by {column}',
  '复制': 'Copy',
  '打开文件目录': 'Open file folder',
  '拖动调整顺序': 'Drag to reorder',
  '大图标': 'Large icons',
  '小图标': 'Small icons',
  '详细信息': 'Details',
  '全选文本': 'Select all text',
  // ui/home_screen.dart
  '打开文件夹…': 'Open folder…',
  '添加文件…': 'Add files…',
  '最近打开': 'Recent',
  '重新读取列表': 'Reload the list',
  '把所选文件移出列表': 'Remove the selected files from the list',
  '退出': 'Exit',
  '取消选择': 'Deselect',
  '反选': 'Invert',
  '选择': 'Select',
  '预览': 'Preview',
  '元数据': 'Metadata',
  '操作': 'Actions',
  '日志面板': 'Log panel',
  '主题': 'Theme',
  '跟随系统': 'Follow the system',
  '浅色': 'Light',
  '深色': 'Dark',
  '视图': 'View',
  '设置…': 'Settings…',
  '工具': 'Tools',
  '怎么用…': 'How to use…',
  '关于…': 'About…',
  '帮助': 'Help',
  // ui/log_panel.dart
  '日志（{n}）': 'Log ({n})',
  '清空日志': 'Clear the log',
  '还没有运行过操作。每次运行都会记下完整的 ExifTool 命令和它的输出。':
      'Nothing has run yet. Every run records the full ExifTool command and its output.',
  'ExifTool 以代码 {code} 结束。': 'ExifTool exited with code {code}.',
  // ui/metadata_panel.dart
  '在列表里点一个文件，这里显示它的全部元数据。':
      'Click a file in the list to see all of its metadata here.',
  '搜索标签名、说明或值': 'Search tag names, descriptions or values',
  '复制全部标签': 'Copy all tags',
  '读取失败：{error}': 'Reading failed: {error}',
  '没有匹配的标签': 'No matching tags',
  '已复制到剪贴板': 'Copied to the clipboard',
  '其他': 'Other',
  '文件系统（System）': 'File system (System)',
  '文件属性（File）': 'File attributes (File)',
  '计算值（Composite）': 'Computed values (Composite)',
  // ui/pickers.dart
  '打开这个文件夹': 'Open this folder',
  '添加': 'Add',
  // ui/preview_panel.dart
  '在列表里点一个文件，这里显示它的图片。': 'Click a file in the list to see its picture here.',
  '上一个': 'Previous',
  '下一个': 'Next',
  '打开': 'Open',
  '所在文件夹': 'Show in folder',
  '文件里没有内嵌的预览图，无法显示。': 'The file has no embedded preview to show.',
  '提取预览图失败：{error}': 'Could not extract the preview: {error}',
  '这个格式不能直接显示。': 'This format cannot be shown directly.',
  '正在提取…': 'Extracting…',
  '显示文件里内嵌的预览图': 'Show the embedded preview',
  // ui/run_flow.dart
  '完成：{summary}': 'Done: {summary}',
  '已改回原来的名字：{summary}': 'Renamed back: {summary}',
  '无法执行': 'Cannot run',
  // ui/settings_dialog.dart
  '找不到能运行的 ExifTool。请填 exiftool.exe 的完整路径。':
      'No working ExifTool was found. Enter the full path of exiftool.exe.',
  '可以用：{where}（版本 {version}）': 'Works: {where} (version {version})',
  '设置': 'Settings',
  'exiftool 的路径': 'Path to exiftool',
  '留空：自动在程序旁边和 PATH 里找': 'Empty: look next to the program and on the PATH',
  '选择 exiftool.exe': 'Choose exiftool.exe',
  '正在测试…': 'Testing…',
  '测试这个路径': 'Test this path',
  '写入': 'Writing',
  '默认直接覆盖，不保留备份': 'Overwrite by default, without a backup',
  '留一份 <文件名>_original 很稳妥，但会占空间。关闭后默认留备份。':
      'A <name>_original copy is safe but takes space. Turn this off to keep backups by default.',
  '写入后保留文件的修改时间': 'Keep the file modified time after writing',
  '适合在意“文件是什么时候改的”的场景；专门设置文件时间的操作不受影响。':
      'For when "when was this file changed" matters; operations that set file times are not affected.',
  '打开文件夹时包含子文件夹': 'Include subfolders when opening a folder',
  '列出所有类型的文件': 'List every kind of file',
  '默认只列照片、视频等媒体文件。': 'By default only photos, videos and other media are listed.',
  '默认的文件名格式': 'Default file name format',
  '图片前缀 IMG_，视频自动改用 VID_': 'Photos get IMG_, videos VID_',
  '外观': 'Appearance',
  '语言': 'Language',
  '保存': 'Save',
  // ui/status_bar.dart
  '没有可用的 ExifTool': 'No ExifTool available',
  '去设置': 'Open settings',
  '共 {n} 个文件': '{n} files',
  '显示 {n} 个': 'showing {n}',
  '已选 {n} 个': 'selected {n}',
  '（另有 {n} 个已选文件被筛选隐藏，不参与操作）':
      ' ({n} selected files are hidden by the filter and left out)',
  '处理中': 'Working',
  '就绪': 'Ready',
  '上次：{title}': 'Last: {title}',
  // ui/toolbar.dart
  '重新读取列表里的文件（F5）': 'Read the files in the list again (F5)',
  '把所选文件从列表里移除（不会删除文件）':
      'Remove the selected files from the list (they are not deleted)',
  '筛选：IMG_*.jpg; *001.jpg': 'Filter: IMG_*.jpg; *001.jpg',
  '清除筛选': 'Clear the filter',
  '打开文件夹时也列出子文件夹里的文件': 'Also list files in subfolders when opening a folder',
  '含子文件夹': 'Subfolders',
  '默认只列出照片、视频等媒体文件；\n打开后列出所有文件':
      'By default only photos, videos and other media are listed;\nturn this on to list every file',
  '所有文件类型': 'All file types',
  '全选（Ctrl+A）': 'Select all (Ctrl+A)',
  '反选（Ctrl+Ins）': 'Invert (Ctrl+Ins)',
  '取消选择（Esc）': 'Deselect (Esc)',
  '保留备份：每次写入前留一份 <文件名>_original，可恢复。\n'
          '直接覆盖：不留备份（相当于 -overwrite_original）。':
      'Keep a backup: leave a <name>_original before each write, can be restored.\n'
          'Overwrite: no backup (the same as -overwrite_original).',
  '写入方式': 'Write mode',
  '保留备份': 'Keep a backup',
  '直接覆盖': 'Overwrite',
  '写入后把文件的修改时间改回原值。\n专门设置文件时间的操作不受它影响。':
      'Put the file modified time back after writing.\nOperations that set file times are not affected.',
  '保留文件修改时间': 'Keep the file modified time',
};
