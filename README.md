# flux

Flux 汇率换算

在任意币种卡片上输入金额，其他卡片会一起换算。点击卡片切换走势图的基准币种，长按可拖动排序。

支持 24 种货币和中文、日语、英语界面。可查看 7 天、30 天或 90 天的汇率走势。

## 本地运行

在仓库根目录执行以下命令，然后打开 [http://localhost:8000](http://localhost:8000)。

```sh
python3 -m http.server 8000 --bind 127.0.0.1 --directory dist
```

## 部署

`dist/` 直接存放 HTML、CSS、JavaScript 和图标。把它设为静态网站根目录即可，无需安装依赖或构建。使用 HTTPS 或 localhost 才能启用 Service Worker 离线缓存。

## 数据

- 联网时通过 [Frankfurter](https://api.frankfurter.dev/) 获取每日参考汇率。离线时沿用浏览器缓存或 `dist/data.js` 中的内置数据。
- 币种顺序、偏好和换算历史保存在当前站点的浏览器本地存储中。换域名后，原有记录不会自动迁移。
