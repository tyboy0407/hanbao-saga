# 憨包戰紀

夜市擂台卡牌對戰的雛型，用 Godot 4.7 製作。

**線上玩：<https://tyboy0407.github.io/hanbao-saga/>**（手機請橫拿）

## 玩法

- 每回合多一枚銅板（最多 10 枚），用銅板打出手牌；把對手英雄的生命打到 0 就贏。
- 點手牌再點場地（或直接拖上去）出牌；點自己的手下再點目標來攻擊。
- 手機上按住手牌或場上的手下不放，可以看放大的卡面。

## 連線對戰

1. 一個人選好攤主後按「建立房間」，畫面會出現 6 位數房號。
2. 把房號（或「複製邀請連結」）傳給朋友。
3. 朋友選好攤主後按「加入房間」輸入房號，就會自動開打。

連線是透過公開的 MQTT 伺服器轉送訊息（見 `scripts/net.gd`），不需要自己架伺服器，
但公開伺服器不保證穩定、也沒有隱私保護，只適合朋友之間測試用。

## 開發

用 Godot 4.7 開啟這個資料夾即可執行。常用的檢查指令：

```
godot --headless --path . -- --sim=10     # 電腦互打 10 場，檢查規則有沒有出錯
godot --path . -- --uitest                # 模擬滑鼠操作的介面測試
godot --headless --path . -- --nethost    # 連線測試：建立房間並印出房號，自動打完一局
godot --headless --path . -- --netjoin=房號
```

- `tools/gen_art.py`：產生 `art/` 裡所有的像素圖。
- `tools/make_fonts.py`：產生 `fonts/` 裡的字型（只包含遊戲用到的字）。
  **在程式或卡牌裡加了新的字之後要重新跑一次**，否則網頁版會出現方框。

## 發佈

推送到 `main` 分支後，GitHub Actions（`.github/workflows/deploy.yml`）會自動匯出網頁版並更新 GitHub Pages。

## 授權說明

內附字型是 Noto Sans TC 的子集，採 SIL Open Font License 1.1，見 `fonts/LICENSE.txt`。
