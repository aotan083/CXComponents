# TCStatusBar 取説

作者: aotan083
日付: 2026-11-29
版: 1.0

---

**クラス名**：`TCStatusBar`（親は `TStatusBar`）／**ユニット**：`uCStatusBar`／**パレット**：`CX`

エディタ・一覧・検索ボックスを結ぶだけで、ステータスバーに状態を出す部品です。アプリ側で `OnCursorChange` などに書く必要はありません（それらのイベントはそのまま使えます）。

## 出る内容

| パネル | 中身 | 例 | 結ぶ部品 |
|---|---|---|---|
| 0 | 挿入／上書 | `挿入` | `Editor` |
| 1 | 行・桁 | `12 行 : 5 桁` | `Editor` |
| 2 | 文字コード | `UTF-8` | `Editor` |
| 3 | 選択文字数・総行数 | `選択 24 文字 / 全 380 行` | `Editor` |
| 4 | 言語 | `markdown` | `Editor` |
| 5 | メッセージ | `3 個の項目を選択`、`検索中… 128 件` | `ListView`・`FileTree`・`SearchBox` |

結んだ部品に必要なパネルは、自動で足されます。もうあるパネルの幅や中身は変えません。

## プロパティ

| 名前 | 型 | 内容 |
|---|---|---|
| `Editor` | TComponent | TCMonacoEditor・TCSynEdit・TCsEditor のどれか。ほかの部品を入れると `EInvalidOperation` |
| `ListView` | TComponent | TCListView。項目の数・選んだ数を、メッセージのパネルに出す |
| `FileTree` | TComponent | TCFileTree。選んでいるパスを、メッセージのパネルに出す |
| `SearchBox` | TComponent | TCSearchBox。検索の件数を、メッセージのパネルに出す |
| `ModePanel`・`PositionPanel`・`EncodingPanel`・`SelectionPanel`・`LanguagePanel`・`MessagePanel` | Integer | 各項目を出すパネルの番号。既定 0・1・2・3・4・5。`-1` なら出さない |
| `PositionFormat` | string | 行・桁の書式。`Format(書式, [行, 桁])`。空なら言語に合わせた既定（`12 行 : 5 桁`／`Ln 12, Col 5`） |
| `Message` | string | 読み取りのみ（実行時）。メッセージのパネルの今の文 |

## メソッド

| 名前 | 内容 |
|---|---|
| `UpdateStatus` | エディタの今の状態で、表示し直す |
| `ShowMessage(AText)` | メッセージのパネルに文を出す（次に部品から知らせがあれば置き換わる） |

## イベント

| 名前 | 内容 |
|---|---|
| `OnEditStatus(Sender, const AStatus: TCEditStatus)` | エディタ用のパネルを更新した直後 |
| `OnMessage(Sender, ASource: TComponent; var AText: string)` | メッセージを出す直前。`AText` を直すと、それが出る |

`TCEditStatus` の項目：`Ready`・`Line`・`Column`・`Overwrite`・`SelLength`・`LineCount`・`Encoding`・`Language`。

## 使い方

フォームに `TCStatusBar` とエディタを置き、オブジェクトインスペクタで `Editor` にエディタを選ぶだけです。

コードで付け替えるとき：

```pascal
CStatusBar1.Editor := CsEditor1;        // 付け替え。前のエディタとは自動で外れる
CStatusBar1.Editor := nil;              // 外す（エディタ用のパネルは空になる）
```

一覧と検索の状況を、1 つのメッセージのパネルに出す：

```pascal
CStatusBar1.ListView := CListView1;
CStatusBar1.SearchBox := CSearchBox1;   // 最後に知らせてきた部品の文が出る
```

メッセージの文を直す：

```pascal
procedure TForm1.CStatusBar1Message(Sender: TObject; ASource: TComponent; var AText: string);
begin
  if ASource = CFileTree1 then AText := 'フォルダー: ' + AText;
end;
```

## 注意

- 文字コードの `UTF-8 BOM` は、TCMonacoEditor・TCsEditor では `Encoding = ceUTF8BOM`、TCSynEdit では `EncodingType = feUTF8` かつ `HasBOM = True` のときに出ます。
- 行・桁は、キー・マウス操作や画面の描き直しのときに更新されます。コードだけで `CaretX` を変えた場合は、次に画面を描くまで遅れることがあります。
- TCMonacoEditor・TCsEditor には、読み取り専用の `Overwrite`（上書きモードか）が加わりました。切り替えは従来どおり `ToggleOverwrite` です。
- 表示の文字は、CXLang の言語（日本語・英語）に従います。
