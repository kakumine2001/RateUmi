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

用 Xcode 16 或更高版本打开 `ios/RateUmi.xcodeproj`，选择 RateUmi 和 iPhone 模拟器运行。真机安装时在 Signing & Capabilities 选择开发团队，按需修改应用标识。

```sh
xcodebuild -project ios/RateUmi.xcodeproj -scheme RateUmi -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

### Android

用 Android Studio 打开 `android/`。命令行构建需要 JDK 17 或 21、Android SDK 35 及 Build Tools 35.0.0。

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
