# RateUmi · 汇率换算

RateUmi 是一款原生 iOS 汇率换算器，支持 iOS 17 及以上版本。[iOS 工程](ios/RateUmi.xcodeproj) 使用 Swift、SwiftUI、Swift Charts 和 URLSession，内置 24 种货币资料、地标图片、图标和离线汇率。应用运行时只依赖系统框架。

## 使用

- 点金额直接输入，其他卡片同步换算。点卡片背景切换基准，点币种名称替换，长按空白处拖动排序。至少保留一张卡片。
- 点走势图查看 7、30、90 天的数据，拖动选择日期，点最高或最低跳到对应报价。添加第三种货币后可选择对比币种。
- 设置支持中文、日本語、English，结果小数位可设为 0、2、4、6。极小的非零结果会增加显示精度。结束编辑后自动在本机保存最近 40 条换算。

## 汇率来源与刷新

- **首页换算**使用 [Rates by Exchangerate.dev](https://exchangerate.dev) 的免费行情，约延迟 15 分钟。手机一次请求美元对其余 23 种货币的报价，以同一时点的价格在本地换算。页面显示报价生效时间，休市时可能更早。报价仅供参考，实际成交价以银行为准。
- **走势图**继续使用 [Frankfurter](https://api.frankfurter.dev/) 提供的欧洲央行每日参考汇率。图表按报价日期显示，最后一个点可能与首页不同。
- **离线与异常**时优先沿用整批有效报价。开市报价最多保留 1 小时，周末或银行间市场休市时最多保留 4 天。缺币、错值、过期或时间不一致的报价整批弃用。没有可用的延迟报价时，首页改用缓存或内置的每日参考汇率，并标明来源和日期。
- **刷新**按数据源分别限频。进入前台时按需检查，首页成功更新后间隔 15 分钟，历史数据间隔 1 小时。可分别手动刷新，同一来源两次请求至少间隔 60 秒。遇到 HTTP 429 时遵守 `Retry-After`，没有有效指示时等待 1 小时。

App 直接通过 HTTPS 请求币种列表或日期范围，无需自建后端、账号或密钥。输入金额和换算记录留在本机。按[免费额度](https://exchangerate.dev/free-plan-limits)，免密钥请求共用每个公网 IP 每分钟 10 次、每小时 100 次的限额。按[服务条款](https://exchangerate.dev/terms)，每个展示该行情的界面均需在报价附近保留可点击的 “Rates by Exchangerate.dev” 链接，禁止将报价作为数据集或接口再分发。

## 构建

用 Xcode 27 或更高版本打开 `ios/RateUmi.xcodeproj`，选择 RateUmi 和 iPhone 模拟器运行。真机安装时在 Signing & Capabilities 选择开发团队，按需修改应用标识。

```sh
xcodebuild -project ios/RateUmi.xcodeproj -scheme RateUmi -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## 测试

在装有 Xcode 27 的 Mac 上，从仓库根目录运行以下命令。测试覆盖 24 × 24 组货币在三个时间范围内的 1,728 种组合，以及输入清洗、精度、基准切换、卡片增删与记录恢复。

```sh
bash scripts/check-exchange.sh
```

上述检查还会离线测试延迟报价校验、限频和回退逻辑。日常 CI 不请求外部汇率服务。需要手动验证两个数据源时，可用 App 的 URLSession 取数逻辑发起真实请求，会占用免密钥请求额度。

```sh
bash scripts/check-live-rates.sh
```

## 自动检查与内部测试

合并到主分支前需通过 iOS PR 检查。工作流按改动范围选择编译和测试。纯文档改动只做范围判断。可在 Actions 手动运行全量检查。

合入新增的 `ios/testflight/*.md` 时，工作流会将文件内容用作英文测试说明并分发内测版。修改已有文件不触发分发。手动重试时，在主分支运行 iOS TestFlight，工作流会根据 Apple 的上传和构建记录分配下一个构建号。

发布凭据只放在允许 main 部署的 GitHub 环境中。PR 不读取签名材料。工作流不会把签名安装包作为公开附件。

- **ios-internal** 使用 APPLE_TEAM_ID、APPSTORE_API_KEY_ID、APPSTORE_API_ISSUER_ID、APPSTORE_API_KEY_P8_B64 四个密钥，以及 ASC_APP_ID 和 ASC_INTERNAL_GROUP_ID 两个变量。只分发到指定的内部组。各组必须关闭自动分发。当前仅使用系统 HTTPS，如新增加密实现需重新评估出口合规声明。
- 合并前的自审、交叉审查、界面确认与清理规则见 [AGENTS.md](AGENTS.md)。正式上架另行处理。
