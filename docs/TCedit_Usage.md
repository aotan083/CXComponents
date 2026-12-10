# TCedit 取説

- 作者：aotan083
- 日付：2026-11-27
- 版：0.4

---

## 1. 概要

データ型・書式・入力の制限を指定できる入力欄です。

| 項目 | 内容 |
|---|---|
| クラス名 | TCedit |
| ユニット名 | uCedit.pas |
| パレット | パレット [cx/grid]（パッケージは cxgrid・設計時は cxgriddsgn） |
| 環境 | Windows 11、Lazarus 5.0 以降（4.8 以前は対象外）、FPC 3.2.2 |

- 値は `Value` で読み書きします。`Text` は使いません。
- フォーカスがないときは、書式で整えた表示になります（例：`¥1,234`）。フォーカスがあるときは、編集しやすい形になります（例：`1234`）。
- 確定は、Enter キーを押すか、フォーカスを外したときです。Esc キーで取り消します。
- TEdit の代わりに使うときは、10章を見てください。

---

## 2. データ型（DataType）

| データ型 | 内容 | 既定の書式 | 既定の配置 |
|---|---|---|---|
| dtText | 文字 | （なし） | 左 |
| dtInteger | 整数 | `#,##0` | 右 |
| dtFloat | 小数 | `#,##0.00` | 右 |
| dtCurrency | 金額 | `¥#,##0` | 右 |
| dtPercent | 割合 | `0.0%` | 右 |
| dtDate | 日付 | `yyyy/mm/dd` | 中央 |
| dtTime | 時刻 | `hh:nn` | 中央 |
| dtDateTime | 日時 | `yyyy/mm/dd hh:nn` | 中央 |
| dtBoolean | 真偽 | `True;False` | 中央 |

- `Format` が空のときは、既定の書式になります。
- `AutoAlignment` が True の間は、配置もデータ型の既定になります。

---

## 3. 書式の書き方（Format）

`Format` に文字列で指定します。書式は表示だけに使い、編集中の文字列と値は変わりません。

### 3.1 dtText
書式は使いません。

### 3.2 dtInteger・dtFloat・dtCurrency

| 記号 | 意味 |
|---|---|
| `0` | 必ず出す桁。足りない桁は0で埋める |
| `#` | あれば出す桁 |
| `,` | 3桁区切り |
| `.` | 小数点。後ろの `0`・`#` の数が小数の桁数（超える部分は四捨五入） |
| `;` | `正;負` または `正;負;ゼロ` の区切り |
| `'文字'` または `"文字"` | 囲んだ文字をそのまま出す |
| `¥` などの記号 | そのまま出す |

- 負の区間を書いたときは、`-` は自動で付きません。必要なら書式に入れます。
- `E` を含む書式は指数表示になります。英字を出すときは、必ず `'` か `"` で囲みます。

| 書式 | 値 | 表示 |
|---|---|---|
| `#,##0` | `1234567` | `1,234,567` |
| `#,##0.00` | `1234.5` | `1,234.50` |
| `0.00` | `3.14159` | `3.14` |
| `000000` | `42` | `000042` |
| `¥#,##0` | `1234` | `¥1,234` |
| `#,##0"円"` | `1500` | `1,500円` |
| `#,##0;▲#,##0` | `-300` | `▲300` |
| `#,##0;▲#,##0;"-"` | `0` | `-` |

### 3.3 dtPercent
`dtFloat` と同じ書き方です。値を100倍して表示し、末尾に `%` が付きます（書式に `%` を書いても書かなくても、1つ付きます）。

| 書式 | 値 | 表示 |
|---|---|---|
| `0.0%` | `0.1234` | `12.3%` |
| `0%` | `0.1234` | `12%` |
| `0.00%` | `1` | `100.00%` |

### 3.4 dtDate・dtTime・dtDateTime

| 記号 | 意味 | 例（2026-11-26 14:05:09） |
|---|---|---|
| `yyyy` | 年（4桁） | `2026` |
| `yy` | 年（下2桁） | `26` |
| `m`・`mm` | 月（`mm` は2桁） | `11` |
| `mmm`・`mmmm` | 月の名前 | `11月` |
| `d`・`dd` | 日（`dd` は2桁） | `26` |
| `ddd` | 曜日（短い） | `木` |
| `dddd` | 曜日（長い） | `木曜日` |
| `h`・`hh` | 時（24時間表記） | `14` |
| `n`・`nn` | 分 | `05` |
| `s`・`ss` | 秒 | `09` |
| `/` | 日付の区切り | `/` |
| `:` | 時刻の区切り | `:` |
| `'文字'` または `"文字"` | 囲んだ文字をそのまま出す | — |
| `年` などの文字 | そのまま出す | — |

- 分は `mm` ではなく `nn` と書きます（`mm` は月です）。
- 日付型には時刻の記号を、時刻型には日付の記号を使わないでください。

| 書式 | 表示 |
|---|---|
| `yyyy/mm/dd` | `2026/11/26` |
| `yy/m/d` | `26/11/26` |
| `yyyy年m月d日` | `2026年11月26日` |
| `yyyy/mm/dd (ddd)` | `2026/11/26 (木)` |
| `hh:nn:ss` | `14:05:09` |
| `h:nn` | `14:05` |
| `yyyy/mm/dd hh:nn` | `2026/11/26 14:05` |

### 3.5 dtBoolean
`真の表示;偽の表示` の形で書きます。`;` がないときは、全体が真の表示になり、偽の表示は空になります。

| 書式 | 値が `1` | 値が `0` |
|---|---|---|
| `True;False` | `True` | `False` |
| `はい;いいえ` | `はい` | `いいえ` |
| `○;` | `○` | （空） |

### 3.6 書式が正しくないとき
表示が値のままになります（エラーにはなりません）。

---

## 4. 入力の制限

書式とは別のプロパティで指定します。

### 4.1 文字の種類（CharKind。dtText のみ）

| 値 | 入力できる文字 | IME |
|---|---|---|
| ckAny | すべて | 変えない |
| ckAlpha | 半角英字 | 閉じる |
| ckDigit | 半角数字 | 閉じる |
| ckAlnum | 半角英数字 | 閉じる |
| ckHiragana | 全角ひらがな（長音符、全角空白を含む） | ひらがな |
| ckKatakana | 全角カタカナ（長音符、全角空白を含む） | 全角カタカナ |
| ckZenDigit | 全角数字 | ひらがな |

IME は、フォーカスを受けたときに切り替わり、フォーカスを失うと元の状態に戻ります（Windows のみ）。「閉じる」の欄でも IME を手で開けますが、許可されない文字は入力できません。

### 4.2 大文字・小文字（CharCase）
`ecUpperCase` で入力が大文字に、`ecLowerCase` で小文字になります。

### 4.3 文字数（dtText のみ）
| プロパティ | 内容 |
|---|---|
| MaxLength | 最大文字数。0 = 制限なし |
| MinLength | 最小文字数。0 = 制限なし。確定時に検査する（値が空のときは検査しない） |

「n文字ちょうど」にするときは、両方を同じ数にします。

### 4.4 数値の桁数
| プロパティ | 対象 | 内容 |
|---|---|---|
| IntDigits | dtInteger・dtFloat・dtCurrency・dtPercent | 整数部の最大桁数（最大15）。0 = 制限なし |
| DecDigits | dtFloat・dtCurrency・dtPercent | 小数部の最大桁数。0 = 制限なし |

### 4.5 データ型ごとの入力できる文字

| データ型 | 入力できる文字 |
|---|---|
| dtInteger | 数字・`-` |
| dtFloat・dtCurrency・dtPercent | 数字・`-`・`.` |
| dtDate | 数字・`/`・`-`・`.` |
| dtTime | 数字・`:` |
| dtDateTime | 数字・`/`・`-`・`.`・`:`・空白 |
| dtBoolean | `1`・`0`・空白（空白で切り替え） |

貼り付けなどで入った文字は、確定時に検査します。全角の数字・記号は半角にして受け付けます。

### 4.6 確定できなかったとき
入力した文字列が、データ型や入力の制限に合わなかったときは、値を変えずに元の表示に戻ります。`OnInvalidInput` で `Accept := True` にすると、入力した文字列をそのまま値にします。

---

## 5. 値の形

`Value` は、次の形の文字列です。

| データ型 | 形 | 例 |
|---|---|---|
| dtText | そのまま | `abc` |
| dtInteger | 符号つき整数。区切りなし | `-1234` |
| dtFloat | 小数点は「.」。区切りなし | `1234.5` |
| dtCurrency | 小数点は「.」。区切りなし。小数は4桁まで | `1234.5` |
| dtPercent | 割合（1 = 100%） | `0.125` |
| dtDate | `yyyy-mm-dd` | `2026-11-26` |
| dtTime | `hh:nn:ss` | `14:50:00` |
| dtDateTime | `yyyy-mm-dd hh:nn:ss` | `2026-11-26 14:50:00` |
| dtBoolean | `1` または `0` | `1` |

- 空の文字列は「値なし」です。どのデータ型でも正しい値として扱います。
- 整数は ±999,999,999,999,999 までです。
- `Value` に書いた文字列は、検査も変換もせず、そのまま入ります。値の形に合わないときは、`IsValid` が False になり、表示も値のままになります。
- 変換して入れたいときは、`AsString` を使います（`'2026/11/26'`、`'1,234'` なども入ります）。

---

## 6. プロパティ

### 6.1 TCedit のプロパティ

| プロパティ | 型 | 読み書き | 既定値 | 内容 |
|---|---|---|---|---|
| DataType | TCeDataType | 読み書き | dtText | データ型。変えても値は変換しない |
| Format | string | 読み書き | '' | 表示の書式（3章）。空 = データ型の既定 |
| Value | string | 読み書き | '' | 確定済みの値（5章） |
| CharKind | TCeCharKind | 読み書き | ckAny | 文字の種類（4.1） |
| MinLength | Integer | 読み書き | 0 | 最小文字数（4.3） |
| IntDigits | Integer | 読み書き | 0 | 整数部の最大桁数（4.4） |
| DecDigits | Integer | 読み書き | 0 | 小数部の最大桁数（4.4） |
| AutoAlignment | Boolean | 読み書き | True | True のとき、配置がデータ型の既定になる。Alignment を書くと False になる |
| DisplayText | string | 読み | — | 表示する文字列 |
| EditText | string | 読み | — | 編集中に出す文字列 |
| IsValid | Boolean | 読み | — | Value がデータ型に合っているか |
| AsString | string | 読み書き | — | 読むと表示用の文字列。書くと値の形に変換して入れる。変換できないときは EConvertError |
| AsInteger | Int64 | 読み書き | — | 整数として読み書きする |
| AsFloat | Double | 読み書き | — | 小数として読み書きする |
| AsCurrency | Currency | 読み書き | — | 金額として読み書きする |
| AsDateTime | TDateTime | 読み書き | — | 日時として読み書きする |
| AsBoolean | Boolean | 読み書き | — | 真偽として読み書きする |

- `AsXxx` を読むとき、値が空なら 0（AsBoolean は False、AsString は空）です。変換できない値のときは EConvertError になります。
- `AsXxx` を書いてもデータ型は変わりません。

### 6.2 使ってよい標準のプロパティ

オブジェクトインスペクタに出るもの：

| プロパティ | 内容 |
|---|---|
| Alignment | 配置（書くと AutoAlignment が False になる） |
| CharCase | 大文字・小文字の変換（4.2） |
| MaxLength | 最大文字数（4.3） |
| ReadOnly | 読み取り専用 |
| Font・ParentFont | フォント |
| Color・ParentColor | 背景色 |
| BorderStyle | 枠の線 |
| AutoSize | 高さをフォントに合わせる |
| PopupMenu | 右クリックのメニュー |
| ShowHint・ParentShowHint・Hint | ヒント |
| Enabled・Visible・TabStop・TabOrder | 通常の部品と同じ |
| Left・Top・Width・Height・Align・Anchors・BorderSpacing・Constraints | 大きさと位置 |

コードからだけ使うもの（オブジェクトインスペクタには出ない）：

| プロパティ | 型 | 読み書き | 内容 |
|---|---|---|---|
| SelStart・SelLength | Integer | 読み書き | 選択の開始位置・長さ（編集中に使う） |
| SelText | string | 読み書き | 選択している文字列（編集中に使う。入れた文字は確定時に検査する） |
| CanUndo | Boolean | 読み | 元に戻せるか |

---

## 7. メソッド

| メソッド | 内容 |
|---|---|
| `function Commit: Boolean` | 編集中の文字列を確定する。確定できれば True、できずに元に戻したら False |
| `procedure Cancel` | 編集中の文字列を捨てて、Value から編集用の文字列に戻す |

使ってよい標準のメソッド：

| メソッド | 内容 |
|---|---|
| `SelectAll` | 全体を選択する |
| `CopyToClipboard`・`CutToClipboard` | 選択している文字列をコピー・切り取りする |
| `PasteFromClipboard` | 貼り付ける（貼り付けた文字は確定時に検査する） |
| `Undo` | 編集中の操作を元に戻す |
| `SetFocus` | フォーカスを移す |

値を空にするときは、`Clear` ではなく `Value := ''` を使います（`Clear` は `Text` を消すだけです。フォーカスがないときは `Value` が変わらず、フォーカスがあるときは確定したときに `Value` が空になります）。

---

## 8. イベント

| イベント | 型 | 呼ぶとき |
|---|---|---|
| OnValueChange | TNotifyEvent | 入力の確定で Value が変わったとき。プログラムから Value を書いたときは呼ばない |
| OnInvalidInput | TCeInvalidInputEvent | 確定時に、入力した文字列が合わなかったとき。`Accept := True` で、入力した文字列をそのまま値にする（既定は False） |

使ってよい標準のイベント（オブジェクトインスペクタに出るもの）：

| イベント | 呼ぶとき |
|---|---|
| OnEnter | フォーカスを受けたとき（`Text` が編集用の文字列になった後） |
| OnExit | フォーカスを失ったとき（確定して、`Text` が表示用の文字列になった後） |
| OnKeyDown・OnKeyUp | キーを押した・離したとき。Enter・Esc は、確定・取り消しの後に呼ぶ |
| OnUTF8KeyPress | 文字を入力したとき。受け付けなかった文字では、`UTF8Key` が空で呼ぶ |
| OnKeyPress | 文字を入力したとき。受け付けなかった文字では呼ばない |

---

## 9. 公開関数

TCedit を使わずに、型の変換や表示だけ使うときの関数です。

| 関数 | 内容 |
|---|---|
| `CeDefaultFormat(ADataType)` | データ型の既定の書式 |
| `CeDefaultAlignment(ADataType)` | データ型の既定の配置 |
| `CeIsValid(ADataType, AValue)` | 値がデータ型に合っているか |
| `CeDisplayText(ADataType, AFormat, AValue)` | 書式で整えた表示用の文字列 |
| `CeEditText(ADataType, AValue)` | 編集中の形の文字列 |
| `CeNormalizeInput(AText)` | 全角を半角にして、前後の空白を取り除く |
| `CeParse(ADataType, AText, out AValue, AFormat)` | 入力された文字列を値の形にする。できれば True。`AFormat`（省略可）は、dtBoolean で書式の表示（`はい` など）を受け付けるときに使う |
| `CeCheckDigits(AText, AIntDigits, ADecDigits)` | 数値の桁数の検査 |
| `CeCharKindMatch(AKind, AText)` | 文字の種類の検査 |
| `CeToInteger／CeToFloat／CeToCurrency／CeToDateTime／CeToBoolean` | 値の形の文字列から数値などに変換する |
| `CeFromInteger／CeFromFloat／CeFromCurrency／CeFromDateTime／CeFromBoolean` | 数値などから値の形の文字列にする |

---

## 10. TEdit と同じように使う

### 10.1 設定
`DataType` を dtText、`CharKind` を ckAny、`Format` を空のまま（どれも置いたときの値）にすると、TEdit と同じように何でも入力できる欄になります。書式はかからず、入力できる文字も TEdit と同じです。

### 10.2 TEdit との違い

| 項目 | TEdit | TCedit |
|---|---|---|
| 値の読み書き | `Text` | `Value`（`Text` は使わない） |
| 初期値（設計時） | オブジェクトインスペクタの `Text` | オブジェクトインスペクタの `Value`（`Text` は出ない） |
| 値が変わるとき | 1文字打つたび | 確定したとき（Enter・フォーカスを外したとき） |
| 値が変わったときのイベント | `OnChange`（1文字ごと） | `OnValueChange`（確定で値が変わったときだけ） |
| Esc キー | 何もしない | 編集中の文字列を捨てて、確定済みの値に戻す |
| フォーカスを受けたとき | `AutoSelect` が True なら全体を選択 | いつも全体を選択 |
| 値を空にする | `Clear` または `Text := ''` | `Value := ''` |

- `Text` には、フォーカスがあるときは編集中のまだ確定していない文字列、ないときは書式つきの表示用の文字列が入っています。`Text` に書いても、すぐには `Value` に入りません。
- 1文字ごとに処理したいときは、`OnKeyUp` を使います（`Text` で編集中の文字列を見られます）。

### 10.3 TEdit にあって、TCedit では使わないもの

| 名前 | 使わない理由・代わり |
|---|---|
| Text | `Value` を使う（10.2） |
| OnChange | TCedit がフォーカスの出入りで `Text` を書き換えるときにも呼ばれるため。代わりに `OnValueChange` を使う |
| Clear | すぐには `Value` が変わらないため（7章）。代わりに `Value := ''` を使う |
| NumbersOnly | 入力の制限（`DataType`・`CharKind`）と重なるため。数字だけにするときは `CharKind := ckDigit` か、数値のデータ型を使う |
| AutoSelect | フォーカスを受けると、いつも全体を選択するため |
| PasswordChar・EchoMode・TextHint・HideSelection・Modified・Options・Layout | オブジェクトインスペクタに出さない（使わない） |
| OnClick・OnDblClick・OnMouseDown などのマウスのイベント・OnEditingDone・OnContextPopup | オブジェクトインスペクタに出さない（使わない） |
| DragMode・DragCursor・OnDragDrop などのドラッグのプロパティ・イベント | オブジェクトインスペクタに出さない（使わない） |

### 10.4 例

```pascal
// 置いたまま（DataType = dtText）で、普通の入力欄として使う
CEdit1.Value := '初期値';            // Edit1.Text := '初期値'; の代わり
S := CEdit1.Value;                   // S := Edit1.Text; の代わり
CEdit1.Value := '';                  // Edit1.Clear; の代わり

// Edit1Change（OnChange）の代わりに、OnValueChange を使う
procedure TForm1.CEdit1ValueChange(Sender: TObject);
begin
  Label1.Caption := CEdit1.Value;   // Enter またはフォーカスを外したときに呼ばれる
end;
```

---

## 11. 使い方の例

```pascal
// 金額（既定の書式 ¥#,##0）
EditPrice.DataType := dtCurrency;
EditPrice.AsCurrency := 1234;            // 表示：¥1,234

// 日付（和風の書式）
EditDate.DataType := dtDate;
EditDate.Format   := 'yyyy年m月d日 (ddd)';
EditDate.AsString := '2026/11/26';       // 値：2026-11-26　表示：2026年11月26日 (木)

// 割合
EditRate.DataType := dtPercent;
EditRate.Format   := '0.0%';
EditRate.AsFloat  := 0.125;              // 表示：12.5%

// 英字だけ・大文字に自動変換・6文字まで
EditCode.CharKind  := ckAlpha;
EditCode.CharCase  := ecUpperCase;
EditCode.MaxLength := 6;

// 郵便番号（数字だけ・7文字ちょうど。先頭の0を残す）
EditZip.CharKind  := ckDigit;
EditZip.MinLength := 7;
EditZip.MaxLength := 7;

// 全角カタカナだけ
EditKana.CharKind := ckKatakana;

// 整数部5桁・小数2桁までの数値
EditQty.DataType  := dtFloat;
EditQty.IntDigits := 5;
EditQty.DecDigits := 2;

// 真偽
EditFlag.DataType := dtBoolean;
EditFlag.Format   := 'はい;いいえ';
EditFlag.AsBoolean := True;              // 表示：はい

// 値の読み出し
var Total: Currency;
Total := EditPrice.AsCurrency;

// 入力が合わなかったときの処理
procedure TForm1.EditPriceInvalidInput(Sender: TObject; const AText: string;
  var Accept: Boolean);
begin
  ShowMessage('金額として読み取れません：' + AText);
  Accept := False;
end;
```

---

## 12. IDE の設定画面

IDE（設計時）で、データ型・書式・桁数・入力の制限を1つの画面で設定できます。表示と入力も、その場で確かめられます。

### 12.1 開き方
- フォーム上の TCedit をダブルクリックする。
- TCedit の右クリックメニューから「書式の設定...」を選ぶ。
- オブジェクトインスペクタの `Format` の［...］を押す（TCedit を1つだけ選んでいるとき）。

### 12.2 設定できる項目

| 見出し | プロパティ | 使えるデータ型 |
|---|---|---|
| データ型 | DataType | すべて |
| 書式 | Format | dtText 以外。データ型ごとの候補から選ぶか、直接書く。空のときは既定の書式 |
| 整数部の桁数 | IntDigits | dtInteger・dtFloat・dtCurrency・dtPercent |
| 小数部の桁数 | DecDigits | dtFloat・dtCurrency（4まで）・dtPercent |
| 文字の種類 | CharKind | dtText |
| 大文字・小文字 | CharCase | dtText |
| 最小文字数・最大文字数 | MinLength・MaxLength | dtText |
| 配置をデータ型に合わせる | AutoAlignment | すべて |
| 配置 | Alignment | すべて（「配置をデータ型に合わせる」がオフのとき） |

使えない項目は灰色になります。桁数・文字数の 0 は「制限なし」です。

### 12.3 確認の欄
- **試しの値**：入力の形で値を書くと（例：`1234`、`2026/11/26`）、**表示**に今の書式で整えた文字列が出ます。値の形にできないときは「（値の形に変換できません）」と出ます。
- **試しの入力**：今の設定のままの TCedit です。実際に打って、桁数や文字の種類の制限を確かめられます。Enter で確定すると、**値**に `Value` が出ます。
- 今の `Value` が、選んだデータ型に合わないときは、赤い字で注意が出ます。

### 12.4 OK・キャンセル
- OK で、設定した項目が TCedit のプロパティに入ります。`Value` は変わりません。
- キャンセルでは、何も変わりません。

### 12.5 画面の言語
- 日本語の Windows では日本語、それ以外では英語で出ます。
- Windows の言語と違う言語で出したいときは、Lazarus のフォルダー（lazarus.exe と同じ場所）に、次の `WebView2.ini` を置きます。置かなくても使えます。

```ini
[CX]
Language=en
```
