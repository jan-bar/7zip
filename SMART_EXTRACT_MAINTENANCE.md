# 智能解压分支维护说明

本文档记录 `smart-extract` 分支的功能设计、源码入口、构建方法和分支更新流程，供后续维护者和 AI 助手使用。修改前先检查工作区状态和当前分支，保留已有的本地修改。

## 分支关系与更新流程

- 当前仓库是 7-Zip 官方仓库的 fork，`origin` 指向个人 GitHub 仓库。
- `main` 由仓库维护者手动同步官方代码，作为本地功能分支的官方代码基线。
- `smart-extract` 基于 `main` 增加右键智能解压、打开解压目录和选中单文件等功能。
- 官方代码更新流程到 `main` 为止。后续只需将更新后的 `main` 合入 `smart-extract`，重新适配并验证功能。不需要 Actions 自动拉取或同步官方仓库。

官方代码已由维护者同步到 `main` 并推送到 fork 后，将 `main` 合入功能分支

```powershell
git status --short --branch
git switch smart-extract
git merge --no-ff main
```

合并前确认工作区干净，或先提交、暂存自己的修改。合并完成并验证后推送 `smart-extract`

```powershell
git push origin smart-extract
```

保留合并提交，以便从历史中看出功能分支何时吸收了 `main` 的更新。不要把 `smart-extract` 重置到 `main`，也不要用强制推送覆盖功能分支历史。

## 冲突处理原则

`main` 更新后合入 `smart-extract` 时，先阅读冲突双方和 `main` 上相关提交，再按功能边界手工合并。

1. 官方代码的功能、修复、资源定义和构建改动应保留。
2. 智能解压改动应基于更新后的官方代码重新适配，避免用旧文件整体覆盖官方文件。
3. 不要对这些核心文件盲目执行 `git checkout --ours` 或 `git checkout --theirs`。合并结果需要同时保留官方新行为与本分支功能。
4. 合并后运行 `git diff --check`，搜索本说明中的实现入口，并重新编译相关目标。优先做干净构建和功能回归。
5. 记录合入的 `main` 提交、冲突文件、处理方式和验证结果，便于下次官方代码更新时参考。

GitHub Actions 的职责是构建和检查 `smart-extract`，不负责更新 `main`、同步官方仓库或解决合并冲突。冲突由维护者在 `smart-extract` 上处理，构建通过也不能代替功能回归。

## 当前 GitHub Actions 状态

当前 `.github/workflows/build.yml` 是官方导入的 macOS 手动构建工作流，只在 `workflow_dispatch` 时运行。它不构建 Windows 资源管理器扩展，也不会自动同步官方代码。

如果希望每次将新 `main` 合入 `smart-extract` 后自动检查智能解压功能，可新增单独的 Windows 工作流，只在 `smart-extract` 推送、针对 `smart-extract` 的 PR 和手动触发时构建。合并并推送后会触发构建。以下示例使用 GitHub Windows Runner 的 MSVC 环境，执行仓库已有的 NMAKE 构建命令，并将常用产物作为 workflow artifact 上传。它不会安装或注册右键菜单扩展，也不会修改分支。

```yaml
name: Smart Extract Windows Build

on:
  push:
    branches: [smart-extract]
  pull_request:
    branches: [smart-extract]
  workflow_dispatch:

permissions:
  contents: read

jobs:
  build-x64:
    runs-on: windows-2022
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@v5

      - uses: ilammy/msvc-dev-cmd@v1
        with:
          arch: amd64

      - name: Build
        shell: cmd
        working-directory: CPP/7zip
        run: nmake.exe CPU=AMD64 NEW_COMPILER=1 MY_STATIC_LINK=1

      - name: Collect binaries
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          $buildRoot = Join-Path $env:GITHUB_WORKSPACE 'CPP/7zip'
          $dist = Join-Path $env:GITHUB_WORKSPACE 'dist/x64'
          New-Item -ItemType Directory -Force -Path $dist | Out-Null
          $artifacts = [ordered]@{
            '7z.exe'      = 'UI/Console/x64/7z.exe'
            '7z.dll'      = 'Bundles/Format7zF/x64/7z.dll'
            '7zG.exe'     = 'UI/GUI/x64/7zG.exe'
            '7zFM.exe'    = 'UI/FileManager/x64/7zFM.exe'
            '7-zip.dll'   = 'UI/Explorer/x64/7-zip.dll'
            '7z.sfx'      = 'Bundles/SFXWin/x64/7z.sfx'
            '7zCon.sfx'   = 'Bundles/SFXCon/x64/7zCon.sfx'
            '7za.exe'     = 'Bundles/Alone/x64/7za.exe'
            '7zz.exe'     = 'Bundles/Alone2/x64/7zz.exe'
          }
          foreach ($name in $artifacts.Keys) {
            $source = Join-Path $buildRoot $artifacts[$name]
            if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
              throw "Build output missing: $source"
            }
            Copy-Item -LiteralPath $source -Destination (Join-Path $dist $name)
          }

      - uses: actions/upload-artifact@v6
        with:
          name: 7zip-smart-extract-windows-x64
          path: dist/x64/
          if-no-files-found: error
          retention-days: 14
```

将示例保存为 `.github/workflows/smart-extract-windows.yml` 后，推送到 GitHub 即可启用。Runner 上的 VS 工具链和 action 版本可能更新，工作流失败时先检查 Actions 日志和官方支持的 runner 镜像。若需要发布安装包，还应另行验证安装器的资源、语言包、签名和升级行为，不能把成功编译等同于安装包验证通过。

## 功能行为

### 资源管理器右键菜单

右键命令标题是 `Extract Here (Smart)`，资源 ID 为 `IDS_CONTEXT_EXTRACT_HERE_SMART`，内部命令为 `kExtractHereSmart`。命令使用当前目录作为输出位置，并通过 `ExtractArchives` 传入智能解压开关。

菜单显示受 7-Zip 文件管理器的右键菜单配置控制。新增菜单位于 `NContextMenuFlags::kExtractHereSmart`。语言字符串在 `CPP/7zip/UI/Explorer/resource2.rc` 中有英文资源，`CPP/7zip/UI/FileManager/LangUtils.cpp` 为没有新 ID 翻译的语言包提供基于“Extract Here”文本的本地化后缀。

### 命令行开关

- `-sps` 开启智能解压。
- `-sps-` 关闭智能解压。
- 开关由 `CPP/7zip/UI/Common/ArchiveCommandLine.cpp` 注册和解析。
- `CPP/7zip/UI/Console/Main.cpp` 的帮助文本包含该选项。

### 智能目录判断

核心逻辑位于 `CPP/7zip/UI/Common/Extract.cpp` 的 `DecompressArchive`。

1. 根据归档读取结果、通配符和排除选项收集实际参与解压的条目 `realIndices`。
2. 逐项查看归档内部路径的第一级名称，超过一个不同根项时即可停止判断。
3. 名称比较使用 `CompareFileNames`，遵循 7-Zip 的大小写模式和平台默认设置。平台默认设置定义在 `CPP/Common/Wildcard.cpp`。它不会探测 macOS 每个卷的实际大小写敏感属性。
4. 只有一个顶层目录且没有顶层文件时，避免在该目录外再套一层同名目录。若目标位置已存在，则选择带 ` (2)`、` (3)` 后缀的新目录，避免直接覆盖该目录。
5. 出现多个顶层项时，若输出路径尚未包含归档名目录，则创建归档名目录。同一输出目录已存在对应目录时使用数字后缀。
6. 仅有顶层文件时直接解到输出目录。

判断使用过滤后的真实解压条目，维护时不要改成无条件枚举所有归档项目，否则会让未选中或被排除的内容改变输出路径。

当前实现仍先构造完整的 `realIndices`，所以前置过滤阶段会遍历归档条目。发现第二个不同根项后提前结束的是根目录归类阶段。不能把这个提前结束描述为完全不遍历归档内容。

### 解压完成后打开目录或选中文件

- `CArchiveExtractCallback` 在每个成功完成的普通文件回调中递增 `NumExtractedFiles`。显式目录项和备用数据流不计入该数量。
- `SingleFilePath` 只在成功解出的普通文件恰好一个时保存该文件实际落盘路径。
- GUI 解压结果通过 `CDecompressStat::OutputDirs` 和 `OutputFiles` 传给 `ExtractGUI.cpp`。成功解压后调用 `OpenExtractedFolders`。这是当前设计，常规 GUI 解压成功也会打开目录。
- 单文件被选中时使用其实际输出路径，确保嵌套文件在正确父目录中选中。
- 文件管理器从归档中复制或拖出内容时，通过 `CAgentFolder::SingleFilePath` 传递单文件结果，再由 `PanelCopy.cpp` 请求打开目标目录。
- `OpenExtractedFolders` 位于 `CPP/7zip/UI/FileManager/ExtractCallback.cpp`。它对同一路径去重，尝试使用 Shell API 选中文件，失败时打开目录。

## 主要源码入口

| 功能 | 文件 |
| --- | --- |
| 智能解压开关解析 | `CPP/7zip/UI/Common/ArchiveCommandLine.cpp` |
| 智能目录推断及结果目录记录 | `CPP/7zip/UI/Common/Extract.cpp` |
| 输出路径和成功文件计数 | `CPP/7zip/UI/Common/ArchiveExtractCallback.h`、`CPP/7zip/UI/Common/ArchiveExtractCallback.cpp` |
| GUI 解压完成后的打开行为 | `CPP/7zip/UI/GUI/ExtractGUI.cpp` |
| Shell 打开目录和选中文件 | `CPP/7zip/UI/FileManager/ExtractCallback.cpp` |
| Explorer 右键菜单命令 | `CPP/7zip/UI/Explorer/ContextMenu.cpp`、`ContextMenu.h`、`ContextMenuFlags.h` |
| 文件管理器菜单配置 | `CPP/7zip/UI/FileManager/MenuPage.cpp` |
| 文件管理器归档复制和拖放结果 | `CPP/7zip/UI/FileManager/PanelCopy.cpp`、`PanelDrag.cpp`、`Panel.h`、`CPP/7zip/UI/Agent/Agent.cpp` |
| 英文菜单资源和本地化回退 | `CPP/7zip/UI/Explorer/resource.h`、`resource2.rc`、`CPP/7zip/UI/FileManager/LangUtils.cpp` |

新增菜单入口、资源 ID、标志位和设置页映射时应一并检查，避免菜单可执行但无法在设置页显示或无法翻译。

## Windows 本地构建

仓库根目录的 `build.bat` 可以一键完成清理、编译和安装包生成。必须传入 `vcvars64.bat` 的绝对路径，路径有空格时需要加引号。

```bat
build.bat "D:\ProgramFiles\VisualStudio\Product\VC\Auxiliary\Build\vcvars64.bat"
```

脚本在清理、编译或打包失败时立即退出并返回对应错误码。清理会递归删除 `CPP/7zip` 目录下各组件的 `x64` 和 `_o` 构建目录，运行前确认其中没有需要保留的文件。

在 Visual Studio x64 Native Tools 命令环境执行

```bat
cd /d D:\code_project\c\project\7zip\CPP\7zip
nmake CPU=AMD64 NEW_COMPILER=1 MY_STATIC_LINK=1
```

也可以先调用 Visual Studio 安装中的 `vcvars64.bat` 初始化环境。`.vscode/tasks.json` 中已有对应 build task。编译输出分布在 `CPP/7zip` 各组件的 `x64` 子目录，`.vscode/package-installer.ps1` 定义了安装包使用的产物映射。

## 回归检查

至少检查以下场景

- 只有一个顶层文件，结果直接落在选定输出目录。
- 一个嵌套文件，归档中同时有显式父目录项，解压后打开其父目录并选中文件。
- 多个顶层目录或文件，输出放入归档名目录。
- 只有一个顶层目录时不重复增加同名层级。
- 目标目录已经存在时选择数字后缀目录，原目录内容保持不变。
- 通过选择文件、通配符和排除选项只解压部分内容时，智能判断依据实际待解压项。
- `-sps` 与 `-sps-` 的命令行行为。
- 文件管理器复制、拖放和普通 GUI 解压的打开行为。
- Linux 上大小写不同的根目录按大小写敏感比较。Windows 按 7-Zip 的默认不敏感规则比较。macOS 跟随 `g_CaseSensitive` 配置，当前代码不读取卷级设置。

构建后检查 `git diff --check` 和工作区状态。提交前不要加入 `x64`、`_o` 等编译目录或测试生成的安装包。
