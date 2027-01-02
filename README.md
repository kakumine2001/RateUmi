# RateUmi · 汇率换算

RateUmi 是一款原生 iOS 汇率换算器，支持 iOS 17 及以上版本。[iOS 工程](ios/RateUmi.xcodeproj) 使用 Swift、SwiftUI、Swift Charts 和 URLSession，支持 161 个货币代码，内置币种资料和离线汇率。应用运行时只依赖系统框架。

## 使用

- 点金额直接输入，其他卡片同步换算。点卡片背景切换基准，点币种名称替换，长按空白处拖动排序。至少保留一张卡片。
- 添加或替换时先显示常用币种，其余按代码首字母分组，iOS 26 及以上版本可用侧边索引跳转。输入完整代码时优先显示对应币种。可以搜代码、当前语言的币名和地区名、英文名、中文名或常用别名，例如 TWD、越南盾、美金。原有地标插画保留，新币种使用地球图案。
- 点走势图查看 7、30、90 天的数据，拖动选择日期，点最高或最低跳到对应报价。添加第三种货币后可选择对比币种。
- 首次打开时自动匹配系统语言，未匹配时使用英语。在设置中点地球图标，可按语言原名、当前界面的译名或英文名搜索 42 种语言。选择后立即生效并保存在本机。
- 选中卡片上的飞机默认飞行，打开 iOS 的「减弱动态效果」后静止。
- 结果小数位可设为 0、2、4、6。极小的非零结果会增加显示精度。结束编辑后自动在本机保存最近 40 条换算。
- 通过 [Frankfurter v2](https://api.frankfurter.dev/v2/currencies) 获取每日参考汇率。内置列表涵盖本次更新时所有标为 `currency` 的代码，包括离岸人民币和特别提款权，未计入加密资产和贵金属。刷新只发送起始日期。所有卡片使用最近一个都有报价的日期，走势只显示两种货币在该日期及之前都有报价的日子。默认成功更新后一小时内不重复请求，也可手动刷新。无网络时使用最近有效缓存或内置数据。请留意报价日期，银行实际成交价可能不同。

## 构建

在 dev-01 上运行 `bash scripts/check-ios.sh`，用 x86Sim 编译模拟器应用并运行换算测试。用 `x86sim device list` 查看设备，在独立的 iPhone 模拟器上验证交互和截图。构建产物放在仓库外。

在 Mac 上用 Xcode 27 或更高版本打开 `ios/RateUmi.xcodeproj`，选择 RateUmi 和 iPhone 模拟器运行。真机安装时在 Signing & Capabilities 选择开发团队，按需修改应用标识。

```sh
xcodebuild -project ios/RateUmi.xcodeproj -scheme RateUmi -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## 测试

在装有 Xcode 27 的 Mac 上，从仓库根目录运行以下命令。测试覆盖 161 × 161 组货币在三个时间范围内的 77,763 种组合，以及多语种数字输入、精度、基准切换、卡片增删、记录恢复、语言搜索和翻译完整性。

```sh
bash scripts/check-exchange.sh
```

要核对线上数据，可将最近 100 天的 [Frankfurter v2 报价](https://api.frankfurter.dev/v2/rates) 保存到本地，再把文件路径传给测试脚本。下面的命令适用于 macOS。

```sh
file=$(mktemp)
curl -fsS "https://api.frankfurter.dev/v2/rates?from=$(date -u -v-100d +%F)" -o "$file"
bash scripts/check-exchange.sh "$file"
```

## 自动检查与内部测试

合并到主分支前需通过 iOS PR 检查。常规 PR 使用 Linux，按改动范围检查发布脚本和运行 Swift 测试。需要在 Mac 上编译时，添加 `ios-mac-checks` 标签或手动运行 iOS PR。TestFlight 仍由 Mac 构建并签名。

合入新增的 `ios/testflight/*.md` 时，工作流会将文件内容用作英文测试说明并分发内测版。修改已有文件不触发分发。手动重试时，在主分支运行 iOS TestFlight，工作流会根据 Apple 的上传和构建记录分配下一个构建号。

发布凭据只放在允许 main 部署的 GitHub 环境中。PR 不读取签名材料。工作流不会把签名安装包作为公开附件。

- **ios-internal** 使用 APPLE_TEAM_ID、APPSTORE_API_KEY_ID、APPSTORE_API_ISSUER_ID、APPSTORE_API_KEY_P8_B64 四个密钥，以及 ASC_APP_ID 和 ASC_INTERNAL_GROUP_ID 两个变量。只分发到指定的内部组。各组必须关闭自动分发。当前仅使用系统 HTTPS，如新增加密实现需重新评估出口合规声明。
- 合并前的自审、交叉审查、界面确认与清理规则见 [AGENTS.md](AGENTS.md)。正式上架另行处理。
