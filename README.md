# FrpDesk

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

在 Mac 上管理 FRP 端口映射。导入已有的 `frpc.ini`，或用表单创建 TCP、UDP、HTTP 和 HTTPS 映射。连接后可以在菜单栏查看状态、复制访问地址。

**[下载 FrpDesk v0.2.3 · macOS 通用安装包](https://github.com/onlyliujiangtao/FrpDesk/releases/download/v0.2.3/FrpDesk-0.2.3.dmg)**　·　[版本说明与 SHA-256 校验文件](https://github.com/onlyliujiangtao/FrpDesk/releases/tag/v0.2.3)　·　[规则速查](FRP-0.38.0.md)

支持 macOS 13 及以上系统，适用于 Intel 和 Apple Silicon。当前内置 **frpc 0.38.0**，需要已有的 frps 服务端。多版本切换计划在二期支持。

## 界面预览

### 从菜单栏管理连接

启用「关闭窗口后继续运行」后，关掉主窗口也能保持连接。点击 Mac 菜单栏的双箭头图标，即可查看当前服务器和连接状态。 已有服务器配置时，启用「仅显示菜单栏图标」可按需加载主窗口。关窗后会释放界面，保留最近 600 条日志，重新打开时会重置临时筛选条件。

<img align="right" src="docs/images/menu-bar.png" width="180" alt="FrpDesk 菜单栏未连接状态，已隐藏服务器名称">

- **连接控制**　离线时可直接连接；连接中可取消；连接成功后可断开或重新连接。
- **端口映射**　表单模式下，连接后显示已注册数和映射总数。例如 `4/5` 表示 5 条映射中有 4 条已注册。
- **复制地址**　展开「端口映射」，将鼠标停在映射名称上可查看完整地址，点击即可复制。选择「管理映射…」可返回主窗口。
- **常用入口**　打开主窗口（⌘O）、查看运行日志、打开设置（⌘,）。退出 FrpDesk（⌘Q）会断开连接。

<br clear="right">

以下主窗口截图使用演示数据。

### 查找和管理映射

按名称、端口或路径搜索，按注册状态筛选。选择多条映射可一次启停，减少重复重连。

![浅色模式下的映射列表和状态筛选](docs/images/home.png)

### 检查请求转发路径

点击映射行查看外部地址和本地服务。下图中，开启前缀移除后，访问 `/docs/items?id=1` 时，本地服务收到 `/items?id=1`。

![映射详情与 HTTP 路径转换示例](docs/images/detail.png)

### 预览 INI 导入结果

保存前可逐条选择映射，跳过冲突项。需要保留插件或引用文件时，可选择关联原生 INI。

<img src="docs/images/import.png" width="700" alt="导入配置前检查映射名称、本地服务和外部地址">

<details>
<summary>查看深色模式</summary>

![深色模式下的映射列表](docs/images/dark.png)

</details>

## 安装和使用

打开下载的 DMG，将 FrpDesk 拖入「应用程序」。更新时先退出旧版，避免多个实例同时连接。当前使用本地临时签名，未做 Developer ID 签名或 Apple 公证。更新后钥匙串可能重新请求授权。

1. 点击侧栏加号，填写已有 frps 的主机名、端口、Token 和 TLS。或导入基本 frpc.ini。
2. 新建映射，填写本地监听地址和端口。TCP、UDP 配远程端口，HTTP、HTTPS 配单个域名。域名解析及虚拟主机端口由服务器管理员配置。
3. 检查全部启用项。连接后这些服务可能对外可达，请只发布已授权且有访问控制的服务。TLS 传输与业务访问认证是两件事。
4. 点击「连接」。已注册表示 frps 接受该映射，外部可达性还取决于防火墙、域名解析及本地服务。检测本地端口只建立 TCP 连接，跳过 UDP。点击映射行打开右侧详情，悬停后点击复制图标或在菜单栏「端口映射」子菜单选择映射即可复制地址。
5. 在设置中按需打开登录自启、启动时自动连接及仅显示菜单栏图标。若系统要求批准，请在「系统设置 → 通用 → 登录项」确认。登录前不运行。关闭窗口时默认询问是否留在菜单栏，可在设置中关闭询问。退出应用会停止 frpc。

## 常用操作

- ⌘F 可搜索映射名称、路径、协议和端口。搜索框旁的批量管理支持全选当前筛选结果，确认后一次性更新。
- 映射详情可查看转发示例、复制地址、检查端口及打开关联日志。测试服务器连接只检查 TCP 端口，正式连接时才校验认证。
- 导入支持拖放文件、追加映射片段和预览冲突。冲突项不可勾选，TCP 本地端口 5900 默认不勾选。原生 INI 由内核校验和读取，不添加表单扩展。
- 运行日志支持暂停、级别筛选、详情和导出。导出会遮盖 IPv4 地址和已识别的凭证字段，分享前仍请检查域名、路径和业务标识。
- 设置分为启动与后台、外观与配置。更新后请检查登录项是否仍指向正确的应用副本。建议先退出旧版，再从固定目录启动新版。

## 使用限制与数据存储

- 一次连接一台服务器。切换会断开原连接，修改启用状态或保存当前配置将重启 frpc。进程退出后可每 5 秒重试，已建立连接的重连由 frpc 处理。日志仅在内存保留最近 600 行。
- 表单模式支持 UTF-8 INI，common 字段为 server_addr、server_port、token、tls_enable。映射支持 type、local_ip、local_port、remote_port、custom_domains、locations、strip_prefix。仅主机名、IPv4 和固定端口。高级配置可关联原生文件。外部 INI 原件可能包含明文 Token，请妥善保管。
- 表单配置存于应用偏好设置，Token 单独放入钥匙串。连接通过标准输入传参。INI 导出仅含启用映射。JSON 备份保留全部映射及启用状态，恢复会新增副本。两种导出均不包含 Token。
- 旧版内核用于兼容指定环境。未包含 frps 服务端或自动更新。

## 开发

安装 Xcode 15 和 Go 1.22 或更高版本后在项目目录执行 `./build.sh`，再执行 `open dist/FrpDesk.app`。Package.swift 可用 Xcode 打开进行代码编辑，单独 swift build 不会封装 frpc 和登录项。

Vendor 下文件来自 https://github.com/fatedier/frp/releases/tag/v0.38.0 的 darwin_amd64 和 darwin_arm64 压缩包，保留原始 LICENSE。构建脚本用 lipo 合并两种架构。

本机回环测试需同版本的本机架构 frps，执行 `./test.sh /path/to/frps`。测试自动分配本机临时端口，验证导入、冲突校验、TLS 登录、TCP 注册、HTTP 请求及断开。

## 开源协议与致谢

FrpDesk 采用 [Apache License 2.0](LICENSE) 授权。

感谢 [frp](https://github.com/fatedier/frp) 项目及其贡献者。FrpDesk 内置的 frpc 来自官方发布的 [v0.38.0](https://github.com/fatedier/frp/releases/tag/v0.38.0)，其原始许可证保留在 [Vendor/LICENSE](Vendor/LICENSE)。
