# TCStatusBar 設計書

作者: aotan083
日付: 2026-11-29
版: 1.0

---

**動作環境**：Lazarus 5.0 以降（FPC 3.2.2）。Lazarus 4.8 以前は対象外。ユニットは `uCStatusBar.pas`（LCL だけを使う）。cx パッケージに入れる。

## 1. 目的と方針

- `TStatusBar` を継承した `TCStatusBar`。`Editor` に TCMonacoEditor・TCSynEdit・TCsEditor のどれかを結ぶと、カーソル・モード・文字コードなどを自動で出す。`ListView`・`FileTree`・`SearchBox` を結ぶと、メッセージのパネルに状況を出す。
- アプリの `OnCursorChange` などのイベントは使わない・横取りしない。エディタ・一覧の側に「状態が変わったことを知らせる先（`TCStatusNotifier`）」を**追加**し、TCStatusBar はそこに登録する。既存の I/F・動きは変えない。
- `uCStatusBar` はエディタ・一覧のユニットを `uses` しない（`uCXLang` のみ）。依存の向きは、エディタ・一覧 → `uCStatusBar`。
- 文字は CXLang（日本語・英語）。

### 1.1 含めないもの

- 変更あり・読み取り専用の表示、行末コード（CRLF/LF）の表示。
- パネルのクリックでの操作。
- TCTreeView・TCFindFile・TCGrepFile との連動。

## 2. パネルの並び

| 番号 | 中身 | 例 | 幅（96 DPI） |
|---|---|---|---|
| 0 | 挿入／上書 | `挿入`・`上書` | 60 |
| 1 | 行・桁 | `12 行 : 5 桁` | 140 |
| 2 | 文字コード | `UTF-8` | 100 |
| 3 | 選択・総行数 | `選択 24 文字 / 全 380 行`・`全 380 行` | 180 |
| 4 | 言語 | `markdown` | 100 |
| 5 | メッセージ | `3 個の項目を選択` | 300 |

- 番号は `ModePanel`・`PositionPanel`・`EncodingPanel`・`SelectionPanel`・`LanguagePanel`・`MessagePanel` で変えられる。`-1` はその項目を出さない。
- 結んだ部品に必要な番号まで、パネルを足す（エディタなら 0〜4、一覧・検索なら 5）。もうあるパネルは触らない。足すときだけ `SimplePanel := False` にする。
- 番号を詰め直すことはしない（`-1` にした番号は空きのまま）。

## 3. 型

```pascal
TCEditStatus = record
  Ready: Boolean;      // False なら、エディタ用のパネルを空にする
  Line, Column: Integer;   // 1 から
  Overwrite: Boolean;
  SelLength: Integer;  // 選択した文字数（0 なら未選択）
  LineCount: Integer;
  Encoding: string;    // 'UTF-8' など
  Language: string;
end;

TCStatusNotifier = class        // 知らせる先の一覧。状態を持つ側が 1 つ持つ
  procedure Add(AListener: TNotifyEvent);      // 同じものは 1 つにまとめる
  procedure Remove(AListener: TNotifyEvent);
  procedure Notify(ASender: TObject);          // 写しを回して呼ぶ（呼び先で登録・解除してもよい）
end;

ICStatusSource = interface  function GetStatusNotifier: TCStatusNotifier;
ICEditStatusSource = interface(ICStatusSource)  procedure GetEditStatus(out AStatus: TCEditStatus);
ICMessageSource    = interface(ICStatusSource)  function GetStatusMessage: string;
```

- interface は CORBA（参照カウントなし）。CORBA の interface は親の interface では `Supports` できないので、`ICEditStatusSource`・`ICMessageSource` のどちらかで探す。

## 4. TCStatusBar

### 4.1 プロパティ・メソッド・イベント

| 名前 | 内容 |
|---|---|
| `Editor: TComponent` | `ICEditStatusSource` を持つ部品。ほかは `EInvalidOperation`（前の結び付きは変えない） |
| `ListView`・`FileTree`・`SearchBox: TComponent` | `ICMessageSource` を持つ部品。ほかは `EInvalidOperation` |
| `…Panel: Integer` | 2 章。既定 0〜5 |
| `PositionFormat: string` | `Format(書式, [行, 桁])`。空なら `sStbPosition` |
| `Message: string`（実行時・読み取り） | メッセージのパネルの今の文 |
| `ShowMessage(AText)` | メッセージのパネルに文を出す |
| `UpdateStatus` | エディタの今の状態で、表示し直す |
| `OnEditStatus(Sender, AStatus)` | エディタ用のパネルを更新した直後 |
| `OnMessage(Sender, ASource, var AText)` | メッセージを出す直前。`AText` を直すとそれが出る |

### 4.2 動き

1. 結んだとき：前の相手から登録を外す → `FreeNotification` → `Notifier.Add(@SourceChanged)` → パネルを足す → 表示する。設計時（`csDesigning`）は登録しない（パネルを足すことだけ行う）。
2. 相手からの知らせ（`SourceChanged`）：相手が `Editor` なら `UpdateStatus`、それ以外なら相手の `GetStatusMessage` をメッセージのパネルに出す。複数つないだときは、最後に知らせてきた部品の文が出る。
3. `UpdateStatus`：`GetEditStatus` → `Ready=False` ならエディタ用の 5 つを空にする → 各パネルに文字を入れる。文字が同じパネルには代入しない（ちらつき防止）。書式が壊れていても例外にしない。
4. 相手が破棄されたとき（`Notification`）：登録は相手と一緒に消えているので外さず、`nil` にしてエディタ用のパネルを空にする。
5. 自分の破棄時：登録を外す。

## 5. 文字コード名

| TCMEncoding（Monaco・sEditor） | TCFileEncoding（TCSynEdit） | 表示 |
|---|---|---|
| ceUTF8 | feUTF8（BOM なし） | `UTF-8` |
| ceUTF8BOM | feUTF8 かつ `HasBOM` | `UTF-8 BOM` |
| ceUTF16LE | feUTF16LE | `UTF-16 LE` |
| ceUTF16BE | feUTF16BE | `UTF-16 BE` |
| ceCP932 | feANSI_SJIS | `Shift_JIS` |
| － | feEUCJP | `EUC-JP` |

名前への変換は、各エディタの `GetEditStatus` の中で行う。

## 6. 相手の部品に足したもの

どの部品も、`FStatusNotifier` を使うときに作り、破棄時に解放する。登録がなければ何もしない。既存のイベントは、同じ順で呼ぶ。

| 部品 | 足した interface | 知らせる所 | 出す文・値 |
|---|---|---|---|
| TCSynEdit | ICEditStatusSource | `StatusChanged` の最後、`EncodingType` の変更、`Language` の変更、`LoadFromFile` の後 | 行=`CaretY`、桁=`CaretX`、上書=`not InsertMode`、選択=`UTF8Length(SelText)`、行数=`Lines.Count` |
| TCMonacoEditor | ICEditStatusSource。読み取り専用の `Overwrite` を足す（`TCMMonacoView.Overwrite` も） | 準備完了・本文の変更・カーソル・モード・表示タブの切り替え・文書一覧の変更・文書の変更（表示中）・`Encoding`・`Language` の変更 | 行数は、本文が変わったときと文書が替わったときだけ数え直す（毎回数えない） |
| TCsEditor | ICEditStatusSource。読み取り専用の `Overwrite` を足す | `InnerStatus` の最後、準備完了、表示タブの切り替え、文書の変更（表示中）、文書一覧の変更、`Encoding`・`Language` の変更 | 選択は、選んでいるときだけ `GetSelLength` |
| TCListView | ICMessageSource | `NotifyFolderChanged`、選択の変更（間引き後） | 選択あり：`sStbSelItems`、なし：`sStbItems`（`Items.Count`） |
| TCFileTree | ICMessageSource | `DoSelectionChanged` の最後 | `SelectedPath` |
| TCSearchBox | ICMessageSource | 検索の開始、結果を一覧へ足すタイマー（検索中だけ。見つけるたびには知らせない）、終了、`ClearSearch` | 検索中：`sStbSearching`、終了：`sStbFound`（上限なら `sStbFoundMax`）、それ以外は空 |

TCSynEdit・TCsEditor のカーソルの知らせは、SynEdit が状態の変化を流すとき（画面を描くとき・キー操作・マウス操作）に出る。コードだけで `CaretX` を変えて、まだ描いていないときは、次に描くまで遅れる（`OnCaretChangeEvent` も同じ）。

## 7. CXLang の文字列

| ID | 日本語 | 英語 |
|---|---|---|
| `sStbInsert` | 挿入 | INS |
| `sStbOverwrite` | 上書 | OVR |
| `sStbPosition` | `%d 行 : %d 桁` | `Ln %d, Col %d` |
| `sStbSelection` | `選択 %d 文字 / 全 %d 行` | `Sel %d chars / %d lines` |
| `sStbLines` | `全 %d 行` | `%d lines` |
| `sStbItems` | `%d 個の項目` | `%d items` |
| `sStbSelItems` | `%d 個の項目を選択` | `%d items selected` |
| `sStbSearching` | `検索中… %d 件` | `Searching... %d found` |
| `sStbFound` | `%d 件` | `%d found` |
| `sStbFoundMax` | `%d 件（上限に達しました）` | `%d found (limit reached)` |

## 8. ファイル

| ファイル | 内容 |
|---|---|
| `source/uCStatusBar.pas` | 新規。型・`TCStatusNotifier`・`TCStatusBar` |
| `source/cSynedit.pas`・`uCmonacos.pas`・`uCmmonacoview.pas`・`uCsEditor.pas`・`CListView.pas`・`CFileTree.pas`・`uCSearchBox.pas` | 6 章の追加 |
| `source/uCXLang.pas` | 7 章の文字列 10 個 |
| `source/design/uCXReg.pas` | パレット `CX` に `TCStatusBar` を登録 |
| `packages/cx.lpk`・`cx.pas` | `uCStatusBar` を追加 |
| `test/tcStatusBar/` | テスト（TCSynEdit・TCsEditor・TCListView 相手の表示、不正な相手、相手の破棄） |
| `source/res/cstatusbar_icon.lrs` | パレット用アイコン（24・36・48px。`test/make_statusbar_icon.ps1` で PNG を作り、`lazres` で変換）。`cxdsgn.lpk` の必須ファイル（LRS）に入れ、`uCXReg` の `initialization` で `{$I cstatusbar_icon.lrs}` を読む |
