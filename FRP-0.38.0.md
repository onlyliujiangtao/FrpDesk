# FrpDesk 0.2.0 · frpc 0.38.0 规则速查

## 如何选择入口

- **导入 INI** 适合可视化编辑。可以导入带 [common] 的完整配置，也可以选中已有表单服务器，追加只有映射段的文件。没有 local_ip 时默认为 127.0.0.1。重复名称或同协议、同外部端点的冲突会在预览中标注，可以跳过冲突项。修改前请检查所有待启用的服务。
- **关联原生 INI** 适合已有完整高级配置。关联时使用内置 frpc verify 校验，不会自动建立新连接。连接时从原文件所在目录读取最新配置，includes、相对证书路径与插件配置由 frpc 自己解析。只关联可信文件，留意自动连接会读取后续修改。程序只记录文件位置，不移动、不重写源文件。原文件及其引用文件需自行备份和保护。主界面列出主文件配置段，不提供逐条编辑与开关。为避免泄露凭据，应用仅显示少量事件。使用 log_file 时状态展示可能不完整。
- 校验通过表示内核接受配置语法。未知字段可能被忽略。服务端权限、端口开放、插件运行、证书及网络可达性要另外测试。

## 代理类型

| type | 用途 | 入口及要点 |
| --- | --- | --- |
| tcp | TCP 端口映射 | 表单固定端口。原生支持 remote_port = 0 请求分配端口 |
| udp | UDP 端口映射 | 表单固定端口。TCP 端口检测不适用 |
| http | 按域名、路径转发 | 表单支持单域名和 locations。原生还支持多域名、子域名、认证及请求头改写 |
| https | 按域名转发 TLS | 表单支持单域名。不能直接按加密请求里的 URL 路径分流 |
| stcp | 指定访问者的 TCP 服务 | 原生，服务提供方与 visitor 配对 |
| sudp | 指定访问者的 UDP 服务 | 原生，服务提供方与 visitor 配对 |
| xtcp | 点对点 TCP | 原生，依赖网络与 NAT 条件 |
| tcpmux | TCP 连接复用 | 原生，multiplexer 为 httpconnect，需服务端启用对应端口 |

[range:名称] 可以批量映射 TCP 或 UDP 端口，local_port 和 remote_port 的展开数量需匹配。visitor 是访问角色，配置项包括 role、server_name、sk、bind_addr、bind_port。它不属于额外的代理类型。

## HTTP 路径

表单模式按域名和路径区分同一 HTTP 服务下的多条映射。locations 可用英文逗号分隔。建议使用以 / 开头的普通路径。匹配路径与移除前缀是两个独立功能。

| 配置 | 入站请求 | 本地收到 |
| --- | --- | --- |
| locations = /shop，未启用移除 | /shop/items?id=1 | /shop/items?id=1 |
| locations = /shop，strip_prefix = true | /shop/items?id=1 | /items?id=1 |
| locations = /shop，strip_prefix = true | /shop | / |

裸 strip_prefix 是 FrpDesk 表单扩展。启用时由 PathRelay 绑定临时回环端口，按完整路径段移除前缀，保留查询串。它不改写响应正文、重定向或 Cookie。原生模式和独立运行的官方 0.38.0 不执行这项扩展。官方 static_file 插件另有 plugin_strip_prefix，仅作用于该插件。

## 原生 INI 的常用配置

- 连接和认证可配置 server_addr、server_port、user、authentication_method、token、OIDC 客户端参数、authenticate_heartbeats、authenticate_new_work_conns。
- 传输协议 protocol 可选 tcp、kcp、websocket。还可配置 tcp_mux、pool_count、http_proxy、dns_server、heartbeat_interval、heartbeat_timeout、udp_packet_size。
- TLS 支持 tls_enable、tls_cert_file、tls_key_file、tls_trusted_ca_file、tls_server_name、disable_custom_tls_first_byte。
- 运行管理支持 start、includes、login_fail_exit、log_file、log_level、log_max_days、disable_log_color、admin_addr、admin_port、admin_user、admin_pwd、meta_*。
- 映射选项包括 use_encryption、use_compression、bandwidth_limit、group、group_key、proxy_protocol_version、meta_*，具体适用性取决于代理类型与服务端配置。
- 健康检查可配置 health_check_type、health_check_url、health_check_timeout_s、health_check_interval_s、health_check_max_failed。
- 域名和 HTTP 选项包括 custom_domains、subdomain、locations、http_user、http_pwd、host_header_rewrite、header_*。
- 客户端插件有 unix_domain_socket、http_proxy、socks5、static_file、https2http、https2https、http2https，配套参数使用 plugin_*。

## 版本依据与测试范围

[官方完整配置](https://github.com/fatedier/frp/blob/v0.38.0/conf/frpc_full.ini) · [代理定义](https://github.com/fatedier/frp/blob/v0.38.0/pkg/config/proxy.go) · [访问者定义](https://github.com/fatedier/frp/blob/v0.38.0/pkg/config/visitor.go) · [客户端解析](https://github.com/fatedier/frp/blob/v0.38.0/pkg/config/client.go) · [静态文件插件](https://github.com/fatedier/frp/blob/v0.38.0/pkg/plugin/client/static_file.go)

已校验官方完整示例并补测 SUDP 配对语法。已在本机回环实际测试 TCP、五条同域名 HTTP 路径、开启和关闭前缀移除、查询串、编码路径、原生 includes。未对全部插件、点对点网络或外部服务器逐项实测。
