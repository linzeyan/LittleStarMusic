# 小星星樂器

給 5 歲以下孩子的 iPad 電子琴和吉他。跟著星星按，就能彈完一首歌。不連網、沒有廣告、沒有內購。

Little Star Music: a keyboard and a guitar for children 5 and under, on iPad.

產品頁：<https://linzeyan.github.io/LittleStarMusic/>

## 功能

- **跟著星星彈。** 數字是什麼顏色，就按什麼顏色的琴鍵或和弦色塊。星星停在下一個音，按對了才往前走。按到別的琴鍵一樣會響，不扣分。
- **電子琴。** 可以多指一起按，手指滑過琴鍵會連續發聲。音色有鋼琴、電鋼琴、風琴、鐵琴、木琴和馬林巴。
- **吉他。** 一手選和弦色塊，一手撥亮起來的那條弦，整排刷過去也可以。和弦選對了，每撥一下，旋律就跟著往前走。有古典吉他和木吉他兩種聲音。
- **聽一次。** 按播放鍵，App 會照速度彈給孩子聽，同時亮出按的位置。
- **大人專區。** 在首頁長按齒輪一秒打開。可以輸入自己的簡譜，也可以把琴鍵標示改成 Do Re Mi 或 C D E，或切換正體中文和英文。

## 安裝

[在 App Store 免費下載](https://apps.apple.com/app/%E5%B0%8F%E6%98%9F%E6%98%9F%E6%A8%82%E5%99%A8/id6851136885)。需要 iPad 和 iPadOS 15 以上，橫向使用。

## 自己寫曲子

在大人專區按「新增曲子」，用數字寫下旋律，用方括號標和弦：

```
[C] 1 1 5 5 | [F] 6 6 [C] 5 - |
```

| 寫法 | 意思 |
|---|---|
| `1`–`7`、`0` | 音、休止 |
| `1'`、`5,` | 高八度、低八度 |
| `#4`、`b7` | 升、降 |
| `5_`、`5.`、`-` | 半拍、一拍半、多一拍 |
| `[C]` | 從這裡開始的和弦，可以用 C、Dm、Em、F、G、Am，一首最多四個 |

曲子一律用 C 大調寫，數字、琴鍵和顏色才會一直對得上。沒有寫和弦的曲子只會出現在電子琴。

## 隱私

App 不連網、不要求權限，也不收集資料。自己寫的曲子只存在這台 iPad。詳見 [PRIVACY.md](PRIVACY.md)。

## 從原始碼建置

需要 Xcode 27 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。`LittleStarMusic.xcodeproj` 由 `project.yml` 產生，不進版控。

```bash
make setup      # 安裝工具和 pre-push hook
make run        # 建置並在模擬器打開
make check      # 格式檢查、單元測試、UI 測試
make device     # 用 USB 裝到 iPad
make help       # 所有指令
```

要裝到自己的 iPad，把 `project.yml` 的 `DEVELOPMENT_TEAM` 換成你的 Team ID。聲音和圖片已經放在 repo 裡，建置時不需要下載；`make samples` 和 `make art` 可以從原始來源重做。

## 來源與授權

- 鋼琴、電鋼琴、風琴、鐵琴、木琴、馬林巴：[Versilian Community Sample Library](https://github.com/sgossner/VCSL)，CC0 1.0
- 古典吉他：[FreePats Spanish Classical Guitar](https://freepats.zenvoid.org/Guitar/acoustic-guitar.html)，CC0 1.0
- 木吉他：[Shinyguitar](https://github.com/sfzinstruments/karoryfer.shinyguitar)，CC0 1.0
- 曲子的圖：[Microsoft Fluent Emoji](https://github.com/microsoft/fluentui-emoji)，MIT，授權全文在 [Art/LICENSE](LittleStarMusic/Resources/Art/LICENSE)
- 內建曲子的旋律都已經是公有領域，App 不含歌詞

## 問題回報

請到 [Issues](https://github.com/linzeyan/LittleStarMusic/issues) 留言。

## 贊助

贊助完全自願，不會解鎖任何功能。除了 Ko-fi，也可以用 [USDT 或 BTC](https://linzeyan.github.io/zh-tw/support/)。

<a href="https://ko-fi.com/C7A32D2NFU"><img height="36" src="https://storage.ko-fi.com/cdn/kofi6.png?v=6" alt="Buy Me a Coffee at ko-fi.com"></a>
