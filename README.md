# RateUmi · 汇率换算

| 平台 | 工程 | 最低系统 | 实现 |
| --- | --- | --- | --- |
| [iOS](ios/) | [RateUmi.xcodeproj](ios/RateUmi.xcodeproj) | iOS 17 | Swift、SwiftUI、Swift Charts、URLSession |
| [Android](android/) | [Gradle 工程](android/app/) | Android 9（API 28） | Java、Android Views、Canvas、HttpURLConnection |

两个 App 各自实现界面、计算、存储、手势与联网。每个工程都包含自己的 24 种货币资料、地标图片、图标和离线汇率，无需另一个工程参与构建。应用运行时只依赖系统框架。

## 使用

- 点金额直接输入，其他卡片同步换算。点卡片背景切换基准，点币种名称替换，长按空白处拖动排序。至少保留一张卡片。
- 点走势图查看 7、30、90 天的数据，拖动选择日期，点最高或最低跳到对应报价。添加第三种货币后可选择对比币种。
- 设置支持中文、日本語、English，结果小数位可设为 0、2、4、6。极小的非零结果会增加显示精度。结束编辑后自动在本机保存最近 40 条换算。
- 通过 [Frankfurter](https://api.frankfurter.dev/) 获取欧洲央行每日参考汇率。请求只包含日期范围。默认成功更新后一小时内不重复请求，也可手动刷新。无网络时使用最近有效缓存或内置数据。请留意报价日期，银行实际成交价可能不同。

## 构建

### iOS

用 Xcode 27 或更高版本打开 `ios/RateUmi.xcodeproj`，选择 RateUmi 和 iPhone 模拟器运行。真机安装时在 Signing & Capabilities 选择开发团队，按需修改应用标识。

```sh
xcodebuild -project ios/RateUmi.xcodeproj -scheme RateUmi -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

### Android

用 Android Studio 打开 `android/`。命令行构建需要 JDK 17 或 21、Android SDK 36 及 Build Tools 35.0.0。

```sh
cd android
./gradlew :app:assembleDebug :app:lintDebug
```

调试包位于 `android/app/build/outputs/apk/debug/app-debug.apk`。分发正式版时请使用自己的发布签名。

## 两端对照测试

在仓库根目录运行。测试覆盖 24 × 24 组货币、三个时间范围、输入清洗、精度、基准切换、卡片增删与记录恢复。JVM 测试使用本机的 `org.json:json:20240303` 模拟 Android 系统 JSON 接口，仅用于测试。将 `JSON_JAR` 指向该 jar 的绝对路径。

```sh
work=$(mktemp -d)
swiftc ios/RateUmi/Exchange.swift ios/Tests/main.swift -o "$work/ios-test"
"$work/ios-test" > "$work/ios"
javac -d "$work" -cp "$JSON_JAR" android/app/src/main/java/dev/kakumine/rateumi/Exchange.java android/tests/ExchangeTest.java
java -ea -cp "$work:$JSON_JAR" dev.kakumine.rateumi.ExchangeTest > "$work/android"
diff -u "$work/ios" "$work/android"
```

## 自动检查与内部测试

合并到主分支前需通过 iOS PR、Android PR、Parity 三项检查。工作流按改动范围选择编译和测试。纯文档改动只做范围判断。可在 Actions 手动运行全量检查。汇率对照测试在安装 Xcode 27 和 JDK 17 的 Mac 上运行 `bash scripts/check-exchange.sh parity`，会下载并校验测试依赖，逐行比较 1,728 组结果。

| 平台 | 何时触发内测 | 手动重试 |
| --- | --- | --- |
| iOS | 合入新增的 `ios/testflight/*.md`，内容作为英文测试说明。修改已有文件不触发。 | 在主分支运行 iOS TestFlight，按 Apple 的上传和构建记录分配下一个构建号。 |
| Android | 在任务分支运行 `python scripts/prepare-android.py "What to try"` 并提交版本号和测试说明。合并后仅在版本号增加时发布。 | 在主分支运行 Android internal release。同一版本已进入内测时跳过重复分发。 |

发布凭据只放在允许 main 部署的 GitHub 环境中。PR 不读取签名材料。工作流不会把签名安装包作为公开附件。

- **ios-internal** 使用 APPLE_TEAM_ID、APPSTORE_API_KEY_ID、APPSTORE_API_ISSUER_ID、APPSTORE_API_KEY_P8_B64 四个密钥，以及 ASC_APP_ID 和 ASC_INTERNAL_GROUP_ID 两个变量。只分发到指定的内部组。各组必须关闭自动分发。当前仅使用系统 HTTPS，如新增加密实现需重新评估出口合规声明。
- **android-internal** 使用 ANDROID_KEYSTORE_BASE64、ANDROID_KEYSTORE_PASSWORD、ANDROID_KEY_ALIAS、ANDROID_KEY_PASSWORD 和 GOOGLE_PLAY_SERVICE_ACCOUNT_JSON。首次在 Play Console 完成内测发布后，设置 PLAY_INTERNAL_ENABLED=true 和 PLAY_DRAFT=false。关闭上传仍会构建并验证 APK 和 AAB。PLAY_DRAFT=true 仅允许在空轨道准备首份草稿。已有草稿或待处理的发布时停下，避免覆盖。
- 合并前的自审、交叉审查、界面确认与清理规则见 [AGENTS.md](AGENTS.md)。正式上架另行处理。
