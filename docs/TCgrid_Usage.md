# TCgrid 取説

- 作者：aotan083
- 日付：2026-12-02
- 版：0.7

TCgrid は、データを「見る」ための表（グリッド）です。**読込・並べ替え・絞り込み・検索・置換・コピー・保存**ができます。行数の上限は、メモリが許す範囲です（100万行程度なら、どれも1秒前後で動きます）。セルを選択し編集する機能はありません。行の編集（新規登録・修正・削除）には、TCgrid を継承した **TCeditGrid**（TCeditGrid_Usage.md）を使います。TCgrid の機能は、すべて TCeditGrid でも使えます。
この取説は、2部に分かれています。

- **第1部 デモで覚える**：住所録を例に、「読込・並べ替え・絞り込み・検索・置換・色付け・保存」のやり方を、コードつきで説明します。まず、ここだけ読めば使えます。
- **第2部 リファレンス**：プロパティ・メソッド・イベントの一覧です。調べたいときに引きます。

---

# 第1部 デモで覚える（住所録を見る）

住所録（項番・郵便番号・住所・氏名・年齢・性別・職業・勤務地）を、CSV から読み込んで、見る・探す・並べるアプリを作ります。完成形は、編集機能つきで `demo\Lazarus\tcEditGrid` にあります（TCeditGrid を使っていますが、ここで説明する部分は TCgrid と同じです）。サンプルのデータは、`demo\Lazarus\tcEditGrid\data\sample.csv`（架空の20件）です。

## G1. 部品を置いて、列を作る

1. 設計時のパッケージ `cxgriddsgn` をインストールし（Lazarus に入れる手順は README.md）、パレット [cx/grid] から **TCgrid** をフォームに置きます。名前は `Grid`、`Align` は `alClient` にします。
2. `Columns`（「…」ボタン）で、列を作ります（コードで作るなら `Grid.Columns.Add`。下の「コードで作るときは」の例）。

| 列 | Title.Caption | Width | その他の設定 |
|---|---|---|---|
| 1 | 項番 | 50 | `DataType = dtInteger` |
| 2 | 郵便番号 | 90 | |
| 3 | 住所 | 280 | |
| 4 | 氏名 | 110 | |
| 5 | 年齢 | 50 | `DataType = dtInteger` |
| 6 | 性別 | 70 | `InputKind = ikComboBox`、`Items` に `男`・`女`・`その他` |
| 7 | 職業 | 100 | |
| 8 | 勤務地 | 170 | |

3. `ShowFilterRow` を `True` にします（見出しの下に、検索行が出ます）。

コードで作るときは、こう書きます。

```pascal
with TCgridColumn(Grid.Columns.Add) do
begin
  Title.Caption := '年齢';
  Width := 50;
  DataType := dtInteger;           // 数として、右寄せ・数の順に並べ替え
end;
```

> **行と列の番号に注意**：`Grid.Cell[列, 行]` の「列」「行」は、**固定の行・列を含めた番号**です。行番号の列が 0 なので、項番が **1**、郵便番号が **2** … です。行は、見出しが 0、検索行が 1 なので、データの最初の行は **2** です。
> 迷うときは `Grid.DataCell[列, データ行]` を使います。データ行は、データの並びの位置で、**0 から**数え、並べ替え・絞り込みで変わりません。
> ```pascal
> Grid.DataCell[4, 0].Value := '山田 太郎';     // 先頭のデータの氏名
> Age := Grid.DataCell[5, 0].AsInteger;         // 先頭のデータの年齢
> ```

## G2. 読込

```pascal
Grid.LoadFromCsv('data\sample.csv');          // 1行目は見出し行として読み飛ばす
LabelInfo.Caption := IntToStr(Grid.DataRowCount) + ' 件';
```

- CSV は UTF-8（BOM があってもなくても可）です。UTF-8 でないときは、Shift_JIS（CP932）として読みます。
- `Columns` を作ってあれば列の数は変わりません。作っていなければ、CSV の項目の数で列が作られ、1行目が見出しになります。
- 100万行程度で 1〜2 秒です。ファイルが開けないときは例外が出て、表は変わりません。
- 1行ずつ足すときは、こう書きます。たくさん足すときは、`BeginUpdate`・`EndUpdate` で囲みます（囲まないと、足すたびに並べ替えをやり直して、遅くなります）。
```pascal
Grid.BeginUpdate;
try
  R := Grid.AddDataRow;                       // 空の行を、データの最後に足す。戻り値はデータ行
  Grid.DataCell[4, R].Value := '山田 太郎';
  Grid.DataCell[5, R].AsInteger := 30;
finally
  Grid.EndUpdate;
end;
```

## G3. 並べ替え

**見出しをクリック**します。▲（昇順）→ ▼（降順）→ なし の順に切り替わります。Shift+クリックで、2つ目以降の列も指定できます（「性別で並べて、その中で年齢順」など）。

- 年齢・日付などは、数の大小で並びます（「100」が「20」より前に来たりしません）。氏名などの文字は、文字コードの順です。
- 空のセルは、昇順でも降順でも、いつも最後です。

コードで並べるとき：

```pascal
Grid.SortBy(5, soDescending);                 // 年齢（列5）を、降順
Grid.SortBy(6, soAscending, True);            // True：前の指定に足す（性別 → 年齢）
Grid.ClearSort;                               // 並べ替えをやめる（元の順）
```

並べ替えても、データは動きません。**見える順番だけ**が変わるので、100万行程度なら 1秒以内で終わります。

## G4. 絞り込み（検索行）

見出しの下の**検索行**のセルをクリックして打ち、Enter（または Tab）を押すと、条件に合う行だけが残ります。複数の列に打つと、全部に合う行だけが残ります。条件を消すと、元に戻ります。

| 列 | 打ち方 | 例 |
|---|---|---|
| 住所・氏名など（文字） | 含む文字。先頭に `=` で完全一致、`^` で前方一致 | `横浜`、`=佐藤 太郎` |
| 年齢（数値） | `>=40`、`<30`、`30~39`（範囲） | `>=60` |
| 日付 | `>=2026/12/01`、`2026/12/01~2026/12/31` | |
| 性別（一覧） | 表示の名前の一部 | `女` |
| 文字の列で、先頭が `/` | **正規表現**（大文字小文字は区別しない） | `/^(佐藤\|鈴木)`、`/[0-9]{3}-[0-9]{4}` |

条件が書き方に合わないときは、その列のセルが赤くなり、絞り込まれません。

コードからも、同じことができます。

```pascal
Grid.FilterText[3] := '横浜';                 // 住所（列3）に「横浜」を含む行だけ
Grid.FilterText[5] := '>=40';                 // 年齢が40以上（住所の条件との AND）
Grid.ClearFilter;                             // 全部の条件を消す
```

## G5. 検索（セルをたどる）と、置換

絞り込まずに、入力した文字を含むセルへ、順に移ります。

```pascal
procedure TForm1.BtnFindClick(Sender: TObject);
begin
  if EdSearch.Text = '' then Exit;
  // 今のセルの次から探す。なければ、先頭から探し直す
  if Grid.Find(EdSearch.Text, [], Grid.Col, Grid.Row) then Exit;
  if not Grid.Find(EdSearch.Text, [], Grid.FixedCols - 1, Grid.FixedRows - 1) then
    ShowMessage('見つかりませんでした。');
end;
```

- 次・前は `Grid.FindNext`・`Grid.FindPrev`、合うセルの数だけ知りたいときは `Grid.CountMatches('横浜', [])` です。
- 大文字小文字を区別するなら `[foMatchCase]`、セル全体が一致するなら `[foWholeCell]`、表示の形（`2026/12/01`、`東京`）で探すなら `[foInDisplay]` を指定します。
- まとめて置換：

```pascal
N := Grid.ReplaceAll('東京都', '東京', []);    // 置き換えたセルの数が返る
ShowMessage(IntToStr(N) + ' か所を置換しました。');
```
数の列では、置換後の値が数として正しくないとき、そのセルは置換しません（`30` → `abc` はしません）。

### 正規表現で探す・置き換える

`Find`・`CountMatches`・`ReplaceAll` のオプションに `foRegExp` を足すと、検索文字が正規表現になります。検索行は、先頭に `/` を付けます（G4）。

正規表現の書き方の詳しい解説（文字クラス・繰り返し・かっこと `$1`・先読みなど）は、正規表現の部品 TRegExpr（Lazarus の `RegExpr` ユニット）の解説を見てください：https://regex.sorokin.engineer/

```pascal
// 「佐藤」か「鈴木」で始まるセルへ移る
Grid.Find('^(佐藤|鈴木)', [foRegExp], Grid.Col, Grid.Row);

// 郵便番号の形（123-4567）のセルの数
N := Grid.CountMatches('^\d{3}-\d{4}$', [foRegExp]);

// 全角・半角の空白を、1つの半角空白にそろえる
Grid.ReplaceAll('[ 　]+', ' ', [foRegExp]);

// 「姓 名」を「名 姓」に入れ替える（$1・$2 が、かっこの中身）
Grid.ReplaceAll('^(\S+) (\S+)$', '$2 $1', [foRegExp, foCurrentColumn]);
```

- 日本語も、1文字は1文字として扱います（`[ぁ-ん]` はひらがな、`.` は1文字）。
- 大文字小文字は、既定で区別しません。区別するなら `foMatchCase` を足します。`foWholeCell` を足すと、セル全体に合うものだけです。
- 書き方が正しくないと `ERegExpr` 例外になります。画面から入力させるときは、先に `CgRegExprError(パターン)` で調べます（正しければ空の文字列、そうでなければ理由が返ります）。
```pascal
Err := CgRegExprError(EdSearch.Text);
if Err <> '' then ShowMessage('正規表現が正しくありません：' + Err);
```
- **空のセルは、正規表現に合いません。**空のセルを探したいときは、並べ替えて最後に集めてください（空は、昇順・降順のどちらでも最後です）。

## G6. 色を付ける

```pascal
Grid.Cell[3, 4].Color := clYellow;            // 1つのセル（列3・行4）の背景
Grid.Cell[3, 4].Font.Color := clRed;          // 文字の色
Grid.Range[1, 2, 8, 5].Color := clSilver;     // 範囲
Grid.Selected.Font.Style := [fsBold];         // 今選んでいる範囲を太字に
```
列全体の色は、列の `CellColor`・`FontColor` で決めます。色は、行に付いてきます（並べ替えても、同じ行の色のままです）。

**値によって色を変える**（例：60歳以上は赤い背景）：

```pascal
procedure TForm1.GridGetCellStyle(Sender: TObject; ACol, ARow: Integer;
  var BackColor, FontColor: TColor; var FontStyle: TFontStyles);
begin
  if (ACol = 5) and (StrToIntDef(Grid.Cell[ACol, ARow].Value, 0) >= 60) then
    BackColor := $CCCCFF;
end;
```
イベント `OnGetCellStyle` に、この手続きを結びます。見えているセルだけ呼ばれるので、行が多くても重くなりません。

## G7. 選択・コピー・拡大縮小

- セルをクリック・ドラッグ・Shift+クリックで、範囲を選びます。**行番号**をクリックで行、**見出しを Ctrl+クリック**で列、左上の角で全部を選びます。
- **Ctrl+C**で、選んだ範囲を、タブ区切りでクリップボードへ入れます（Excel に貼れます）。
- **Ctrl+マウスホイール**で、表が拡大・縮小します（文字・行の高さ・列の幅が、まとめて変わります）。Ctrl+「+」「-」でも変わり、**Ctrl+0** で元の大きさに戻ります。コードからは `Grid.ZoomPercent := 150;`（25〜400、実行時だけ）。使わせたくないときは `Grid.AllowZoom := False;` です。

## G7-2. 列の幅を合わせる・列を入れ替える・列を隠す

見出しまわりの操作は、部品のプロパティを True にするだけで使えます（既定は、どれも False です）。

| プロパティ | 使えるようになる操作 |
|---|---|
| `AllowAutoFit` | 見出しの、列の右の境目を**ダブルクリック**すると、その列の幅が、中身の文字の幅に合う |
| `AllowColMove` | 見出しを**ドラッグ**して、列を入れ替える（ドラッグしないクリックは、これまでどおり並べ替え） |
| `ColumnMenu` | 見出しを**右クリック**で、メニュー：「列の幅を合わせる」「すべての列の幅を合わせる」、「列の表示／非表示」（開くと列の名前が並び、チェックを外すと隠れる。最後に「すべての列を表示する」） |
| `AutoFitOnLoad` | CSV を読み込んだら、自動で全部の列の幅を合わせる |

コードからは、次のように使います。

```pascal
Grid.AutoFitCols;                  // 全部の列の幅を、中身に合わせる
Grid.AutoFitCol(3);                // 3 列目（グリッドの列の番号）だけ
Grid.MoveCol(4, 2);                // 4 列目を、2 列目の位置へ移す（データも一緒に動く）
Grid.Columns[2].Visible := False;  // 3 番目の列（Columns の番号）を隠す
Grid.ShowAllCols;                  // 隠した列を全部出す
```

- 幅の上限は `AutoFitMaxWidth`（既定 400）。測る行は、見えている行の先頭から `AutoFitRows`（既定 5000）行までです（行が多くても、すぐ終わります）。絞り込んだあとに合わせると、見えている行だけで測ります。
- 列の入れ替えは、**Columns を作っているとき**だけです。データ・並べ替えの印・検索行の条件・セルの色も、列と一緒に動きます。**`Columns[i].Index` を直接書き換えず、`MoveCol` を使ってください**（データが一緒に動きません）。
- 隠した列は、検索・置換・件数の対象になりません。**検索行に入れた条件は、隠しても残ります**（見えない条件で絞られているときは、`ClearFilter`）。CSV の保存は、隠した列も書きます。
- TCeditGrid では、編集中の行があるあいだ、列の入れ替えはできません（確定か取り消しのあとで）。

## G8. 保存

```pascal
Grid.SaveToCsv('out.csv');                    // 見出しつき・UTF-8（BOM つき）で、全部の行を書く
Grid.SaveToCsv('out.csv', True, False, True); // 今見えている行だけ（絞り込み・並べ替えのまま）
Grid.SaveToCsv('out.csv', True, True);        // 表示の形で（2026/12/01、¥1,200）。表計算ソフトで見る用
```

## G9. よくある質問

**Q. `Cell[3, 1]` が、思った所と違います。**
列・行は、固定の行・列を含めた番号です（G1 の注意）。データの位置で指したいときは `DataCell[列, データ行]` を使ってください。

**Q. 並べ替えたら、`Cell[3, 2]` の中身が変わりました。**
`Cell` は、画面の位置で指します。並べ替え・絞り込みで、同じ位置に別の行が来ます。同じ行を指し続けたいときは、`RowIdOf(データ行)` で行の番号を覚えておき、`DataRowOfId` で探します。

**Q. 数字が `######` と出ます。**
列の幅が足りません。数値・日付は、途中で切らずに、入らないときは `#` で埋めます。列を広げてください。

**Q. 長い文字が、途中で切れます。**
列の `OverflowMode` を変えます。`omClip`（切って「…」。既定）、`omOverflow`（となりのセルが空なら、そこまで伸ばす）、`omWrap`（折り返す。`WrapLines` で行数）。切れた文字は、マウスを乗せると全文が出ます。

**Q. 正規表現で、空のセルを探せません。**
空のセルは、正規表現に合いません（部品の制限です）。空は、並べ替えると最後に集まるので、そこで探してください。

**Q. 値を打って直したい。**
TCgrid では、できません。TCeditGrid を使ってください（TCeditGrid_Usage.md）。

**Q. たくさんの行を足すと遅い。**
`Grid.BeginUpdate;` と `Grid.EndUpdate;` で囲みます。CSV の読み込みは、中でまとめて行うので、囲まなくても速いです。

**Q. メモリは、どれくらい要りますか？ 行数に上限はありますか？**
文字列を全部メモリに持つので、使うメモリは、データの量（行数×列数×文字数）にほぼ比例します。メモリがあれば、その分だけ扱えます（64GB のメモリなら、それだけ多く）。行数の上限は、整数の範囲（約21億行）、列は 4096 未満です。実際に使う量は、データの文字数で変わるので、実際のデータで確かめてください。

---

# 第2部 リファレンス

ここから先は、一覧表です。調べたいことがあるときに引いてください。

## 1. 概要

データの量に強い表（グリッド）です。表示・検索・絞り込み・並べ替え・置換・読み込み・保存を、速くできます。行数・列数の上限は、メモリが許す範囲です。

| 項目 | 内容 |
|---|---|
| クラス名 | TCgrid（ほかに列の設定 TCgridColumn、セルの設定 TCgridCellStyle・TCgridCellStyles） |
| ユニット名 | uCgrid.pas |
| 継承元 | TCustomDrawGrid |
| パレット | パレット [cx/grid]（パッケージは cxgrid・設計時は cxgriddsgn） |
| 環境 | Windows 11、Lazarus 5.0 以降（4.8 以前は対象外）、FPC 3.2.2 |
| 使うユニット | uCedit |

- データはグリッドの外（行の並び）に持ちます。並べ替え・絞り込みは、データを動かさず、見える行の並びだけを作り直します。
- 値は TCedit と同じ「値の形の文字列」で持ちます（TCedit 取説の値の形を参照）。表示のときだけ、データ型と書式で整えます。
- セルの中で文字を打つ入力はありません（行の入力は TCeditGrid が受け持ちます）。
- `goEditing`・`goRowSelect`・`goAlwaysShowEditor`・`goRowMoving`・`goColMoving` は使えません（外されます）。

### 1.1 行と列の番号
- **画面の行**：グリッドの行番号。`FixedRows` 以降が、見えているデータです。
- **データ行**：データの並びの位置（0 から）。並べ替え・絞り込みで変わりません。
- 列の番号は、固定列を含めたグリッドの番号です。`Columns` の何番目かを知るには `DataColOf(ACol)`（データ列の番号）を使います。
- `DataRowOf(ARow)`：画面の行 → データ行（なければ −1）。`GridRowOf(ADataRow)`：データ行 → 画面の行（見えていなければ −1）。`GridColOf(ADataCol)`：データ列 → グリッドの列。

### 1.2 固定行・固定列
- 固定行：1行目は見出し、`ShowFilterRow` が True のときは2行目が検索行です。`FixedRows` は自動で1または2になります。
- 固定列：1列目は行番号です。行番号は、画面の行の位置から数えます（絞り込み・並べ替えで変わります）。

---

## 2. 列の設定（TCgridColumn）

`Columns` に追加した列の設定です。TGridColumn のプロパティ（`Title`・`Width`・`Visible`・`ReadOnly` など）はそのまま使えます。

| プロパティ | 型 | 既定 | 内容 |
|---|---|---|---|
| DataType | TCeDataType | dtText | データ型（TCedit と同じ） |
| Format | string | '' | 書式（空はデータ型の既定の書式） |
| CharKind・CharCase | | ckAny・ecNormal | 文字の種類・大文字小文字（TCeditGrid が入力で使う） |
| MinLength・MaxLength | Integer | 0 | 最小・最大文字数（同上） |
| IntDigits・DecDigits | Integer | 0 | 整数部・小数部の桁数（同上） |
| AutoAlignment | Boolean | True | True のとき、配置をデータ型の既定にする |
| Alignment | TAlignment | | 配置。書くと AutoAlignment は False になる |
| InputKind | TCgInputKind | ikEdit | 入力の種類。TCgrid では「どう描くか」にだけ使う（4章） |
| Items | TStrings | 空 | ikComboBox の一覧（1行に `値=表示`。`=` がない行は値と表示が同じ） |
| ListOnly | Boolean | False | ikComboBox で、一覧にないものを入れさせない（TCeditGrid が使う） |
| RadioGroupBy | TCgRadioGroupBy | rgColumn | ikRadio の「1つだけ ON」の範囲（TCeditGrid が使う） |
| Filter | string | '' | ikFile のファイルの種類（TCeditGrid が使う） |
| DefaultValue | string | '' | 行を追加したときの初めの値（TCeditGrid が使う） |
| Required | Boolean | False | 確定のとき空を許さない（TCeditGrid が使う） |
| CellColor | TColor | clDefault | 背景色（clDefault はグリッドの色） |
| FontColor | TColor | clDefault | 文字の色 |
| FontStyle | TFontStyles | [] | 文字の飾り |
| OverflowMode | TCgOverflowMode | omClip | 文字がセルの幅に入りきらないときの扱い（5章） |
| WrapLines | Integer | 2 | omWrap のときの、折り返す行数（1以上） |
| Sortable | Boolean | True | 見出しのクリックで並べ替えられる |
| Searchable | Boolean | True | 検索・置換の対象にする |
| FieldName | string | 空 | データベースのフィールドの名前。TCgDBLink が、この列とフィールドを結ぶ（TCgDBLink_Usage.md 1.3）。空なら結ばない |

- `Columns` を使わないときは、`ColCount` の列がすべて既定の設定になります。見出しの文字は `Header[ACol].Value` で書きます。
- 列を使うと、`ColCount` は自動で（固定列 ＋ 表示する列の数）になります。

---

## 3. セルの設定と窓

### 3.1 設定の決まり方
セルの設定は、**セルの設定 → 列の設定 → 既定値** の順に決まります（指定のない項目は次を使う）。
- セルの設定でデータ型を変えても、値は変換しません。値が合わなければ、値をそのまま表示します。
- 固定セル（見出し・検索行・行番号）には、セルの設定は使えません。

### 3.2 窓（ICgridCell）
```pascal
property Cell[ACol, ARow: Integer]: ICgridCell;                      // 画面の行で指す
property DataCell[ACol, ADataRow: Integer]: ICgridCell;              // データ行で指す
property Range[ACol1, ARow1, ACol2, ARow2: Integer]: ICgridCell;     // 画面の行の範囲
property Selected: ICgridCell;                                       // 今選んでいる範囲
property Header[ACol: Integer]: ICgridCell;                          // 列の見出し
```
- 窓は位置を覚えているだけのインターフェースです。Free は要りません。取っておかず、その場で使います。並べ替え・行の追加・削除のあとは、別のセルを指します。
- 範囲・Selected に書くと、範囲の全セルに書きます。読むと、左上のセルの値を返します。
- 見出しの窓では、`Value`・`Color`・`Font.Color`・`Font.Style`・`Alignment` だけが使えます。

| 名前 | 型 | 読み書き | 内容 |
|---|---|---|---|
| Value | string | 読み書き | 値の形の文字列（検査も変換もしない） |
| AsString | string | 読み書き | 表示用の文字列。書くときは変換し、できなければ EConvertError |
| AsInteger・AsFloat・AsCurrency・AsDateTime・AsBoolean | 各型 | 読み書き | 値の形との変換 |
| AsColor | TColor | 読み書き | `#RRGGBB` との変換 |
| Text | string | 読む | 表示用の文字列（書式で整えたもの。コンボは表示の名前） |
| SetText(const AText: string): Boolean | | | 人が打つ形で書く。変換できなければ書かずに False |
| IsEmpty | Boolean | 読む | 値が空か |
| DataType・Format・Alignment | | 読み書き | 3.1 で決まった値を返す。書くとセルの設定に入る |
| InputKind・Items・ListOnly | | 読み書き | 同上（Items は、複数行の文字列） |
| Color | TColor | 読み書き | 背景色 |
| Font | ICgridCellFont | 読む | `Font.Color`・`Font.Style` |
| ReadOnly | Boolean | 読み書き | セルの ReadOnly（TCeditGrid が使う） |
| HasStyle | Boolean | 読む | セルの設定があれば True |
| ClearStyle | | | セルの設定を消す（値は残す） |
| Clear | | | 値を空にする |

- 値を書いても、`OnCellValueChange` は出ません（プログラムからの書き込み）。
- 書いたあと、`AutoResort` が True なら、並べ替え・絞り込みをかけ直します。

### 3.3 セルの設定の集まり（CellStyles）
- `TCgridCellStyles`（TCollection）。窓で書いた設定は、ここに入ります。行は RowId で指すので、並べ替え・絞り込み・行の挿入・削除をしても、設定は同じ行に付いてきます。行を削除すると、その行の設定も消えます。
- 設計時は、`Row`（データ行の位置）と `Col`（データ列の番号）で指して .lfm に保存できます。データが入ってから RowId に変わります。
- 設定は、1セルにつき1つ。列の数は4096未満です。

---

## 4. 入力の種類（InputKind）と描き方

| InputKind | 描き方 |
|---|---|
| ikRadio | 丸（値が `1` のとき塗る）。文字は描かない |
| ikCheck | チェック（値が `1` のとき）。文字は描かない |
| ikComboBox | 一覧の表示の名前（一覧にない値は、そのまま） |
| ikColor | 左に色見本、右に `#RRGGBB` |
| ikDateRange・ikTimeRange・ikDateTimeRange | 「From の表示~To の表示」（値は `From~To`。片方だけも可） |
| ikEdit・ikButton・ikFolder・ikFile・ikDate・ikTime・ikDateTime | データ型・書式のとおり |

- `CgColorToStr(AColor)`・`CgStrToColor(AValue)`・`CgTryStrToColor(AValue, out AColor)`：`#RRGGBB` と TColor の変換です。

---

## 5. 表示

### 5.1 描く順
背景色 → `OnDrawCellBackground` → 選択の色 → 文字。表示用の文字列は、見えているセルだけ作ります。

### 5.2 背景色
- 固定の背景色：列の `CellColor`、`Cell[x, y].Color`、`Range[...].Color`。
- 値や条件による背景色：`OnGetCellStyle` で、`BackColor`・`FontColor`・`FontStyle` を書き換えます（例：値が 100 以上なら赤）。
- 決まる順：セルの設定 → 列の設定 → グリッドの色 → `OnGetCellStyle`。選択中のセルは、選択の色になります。
- 棒グラフ・図形・画像は、グリッドの機能として持ちません。描きたいときは `OnDrawCellBackground` で、渡された `ACanvas`・`ARect` に描きます（背景色は塗ってあり、文字はあとで描かれます。`DefaultDraw` を False にすると文字を描きません）。

### 5.3 セルからはみ出したとき（OverflowMode）
| OverflowMode | 動き |
|---|---|
| omClip | セルの幅で切り、末尾に「…」を付ける |
| omOverflow | となりのセルが空なら、その空の範囲まで文字を伸ばす（左寄せは右へ、右寄せは左へ）。空でなければ切って「…」を付ける |
| omWrap | セルの幅で折り返す。最大 `WrapLines` 行まで。収まらない分は、最後の行を切って「…」を付ける |

- 数値・日付・時刻・日時・真偽の列（dtText と ikComboBox 以外）は、切りません。入りきらないときは、セルを「#」で満たします。折り返しもしません。
- ラジオ・チェックの絵と色見本は、切りません。
- 切れて見えない文字は、マウスを乗せたとき全文をヒントで出します（`ShowCellHint`、既定 True）。

### 5.4 行の高さ
- 既定は固定の高さです。omWrap の列があるときは、その中で最大の `WrapLines` 行ぶんに、全行の高さを広げます。
- `AutoRowHeight` を True にすると、行ごとに、折り返した行数に合わせた高さにします。データ行の数が `AutoRowHeightMaxRows`（既定 10000）を超えたら、自動で無効（固定の高さ）になります。

### 5.5 見出し・行番号
| プロパティ | 型 | 既定 | 内容 |
|---|---|---|---|
| ShowHeader | Boolean | True | 見出しの行を表示する |
| ShowRowNumbers | Boolean | True | 行番号の列を表示する |
| ShowFilterRow | Boolean | False | 検索行を表示する（7章） |
| HeaderHeight | Integer | 0 | 見出しの行の高さ（0 は DefaultRowHeight） |
| RowNumberWidth | Integer | 0 | 行番号の列の幅（0 は桁数に合わせる） |

- 隠しても、行・列の番号は変わりません（高さ・幅が 0 になります）。見出しを隠している間は、見出しのクリックによる並べ替え・選択はできません。
- 見出しの文字は、データ型・書式で整えず、そのまま描きます。見出しの色・文字は、設計時は `Columns` の `Title`、実行時は `Columns[i].Title` か `Header[ACol]` で指定します。

---

## 6. 行・列の操作と選択

### 6.1 データ行
| メソッド | 内容 |
|---|---|
| `function AddDataRow: Integer` | データの最後に空の行を足す。データ行の位置を返す |
| `procedure InsertDataRow(ADataRow: Integer)` | その位置に1行入れる（並べ替えがないときだけ、画面でもその位置に見える） |
| `procedure DeleteDataRow(ADataRow: Integer)` | 1行消す |
| `procedure DeleteSelectedRows` | 選んでいる行を全部消す |
| `function GetRow(ADataRow: Integer): TStringArray` | 行の値（値の形）を取り出す |
| `procedure SetRow(ADataRow: Integer; const AValues: TStringArray)` | 行の値を置き換える |
| `function RowIdOf(ADataRow: Integer): Int64` | RowId（行を作った順の一意の番号。並べ替え・挿入・削除で変わらず、再利用しない） |
| `function DataRowOfId(AId: Int64): Integer` | RowId → データ行（なければ −1） |
| `procedure Clear` | データとセルの設定を全部消す |
| `procedure BeginUpdate`・`EndUpdate` | まとめて変えるとき、並べ替え・再描画を1回にする |
| `property DataRowCount: Integer` | データ行の数（絞り込んでも変わらない） |

### 6.2 列
| メソッド | 内容 |
|---|---|
| `function AddCol: Integer` | 最後に1列足す |
| `procedure InsertCol(AIndex: Integer)` | その位置に1列入れる（全データ行に空の値を入れる） |
| `procedure DeleteCol(AIndex: Integer)` | 1列消す（その列の値・セルの設定・検索行の条件・並べ替えの指定も消す） |
| `function MoveCol(AFromCol, AToCol: Integer): Boolean` | 列を、その位置へ移す（データ・セルの設定・並べ替え・検索行の条件も一緒）。Columns が無い・固定列・編集中は False |
| `procedure ShowAllCols` | 隠している列を、全部出す |
| `function AutoFitCol(ACol: Integer): Integer` | 列の幅を、中身に合わせる。決めた幅を返す（固定列・隠した列は −1） |
| `procedure AutoFitCols` | 隠していない全部の列の幅を、中身に合わせる |

### 6.3 選択
| 操作 | 選ぶ範囲 |
|---|---|
| 固定でないセルのクリック・ドラッグ・Shift+クリック | セルの範囲 |
| 行番号のクリック（ドラッグではなく Shift+クリックで範囲） | その行の全列 |
| 見出しの Ctrl+クリック（Ctrl+Shift+クリックで範囲） | その列の全行 |
| 左上の固定セルのクリック・Ctrl+A | 全部 |
| Shift+Space | 今の行 |
| Ctrl+Space | 今の列 |
| Ctrl+C | 選んだ範囲を、タブ区切り・改行区切りでクリップボードへ（`CopyAsDisplay` が False なら値の形、True なら表示用の文字列） |

- メソッド：`SelectRows(AFrom, ATo)`・`SelectCols(AFrom, ATo)`・`SelectCells(ACol1, ARow1, ACol2, ARow2)`・`SelectAllCells`・`function SelectionKind: TCgSelectionKind`（skCell・skRow・skCol・skAll）。
- 貼り付けは TCgrid ではできません。

---

## 7. 検索行・並べ替え・検索・置換

### 7.1 検索行
`ShowFilterRow` を True にすると、見出しの下に、列ごとの条件を打つ行が出ます。セルをクリックして打ち、Enter・Tab・フォーカスが外れたときに絞り込みます（Tab で次の列、Esc で取り消し）。`FilterDelay`（ミリ秒、既定 0）を指定すると、打つのを待ってから絞り込みます。

| データ型 | 条件 | 例 |
|---|---|---|
| dtText | 部分一致（大文字小文字を区別しない）。先頭に `=` で完全一致、`^` で前方一致 | `りん`、`=りんご` |
| 数値型（dtInteger・dtFloat・dtCurrency・dtPercent） | `=`・`<>`・`<`・`<=`・`>`・`>=` と数。`a~b` で範囲 | `>=100`、`10~20` |
| dtDate・dtTime・dtDateTime | 同上（入力と同じ書き方） | `>=2026/12/01`、`2026/12/01~2026/12/31` |
| dtBoolean | `1`・`0`（または書式の表示） | `1` |
| ikComboBox の列 | 一覧の表示の名前の部分一致 | `東` |

- 複数の列に条件があるときは、全部に合う行（AND）だけを見せます。
- 書き方に合わない条件は無効（絞り込まない）で、セルを赤く表示します。
- 値が空の行は、数値・日付などの条件に合いません。
- プログラムから：`FilterText[ACol]`（条件を書く・読む）、`ClearFilter`。`OnFilter` で、条件に合った行をさらに隠せます。

### 7.2 並べ替え
- 見出しのクリックで、その列を昇順 → 降順 → なし と切り替えます。Shift+クリックで2列目以降を足します。見出しに ▲・▼ を描きます。`Sortable` が False の列は並べ替えません。
- `SortBy(ACol, AOrder, AAppend = False)`・`ClearSort`・`Resort`・`SortOrder[ACol]`。`SortCaseSensitive`（既定 False）で、文字の並べ替えの大文字小文字の区別を決めます。
- 数値・日付・時刻・日時・真偽は値の大小、文字は UTF-8 の文字コード順（コンボは表示の名前の文字順）。
- 空の値は、昇順・降順のどちらでも最後。同じ値の行は、元の順（RowId の順）を保ちます。
- データが変わったとき、並べ替えは自動でかけ直します（`AutoResort`、既定 True。False のときは `Resort` を呼ぶまでそのまま）。

### 7.3 検索
| メソッド | 内容 |
|---|---|
| `function Find(const AText: string; AOptions: TCgFindOptions; AStartCol, AStartRow: Integer): Boolean` | 見えている行の中で、次に合うセルへ移る |
| `function FindNext: Boolean`・`FindPrev: Boolean` | 前回の条件で、次・前を探す |
| `function CountMatches(const AText: string; AOptions: TCgFindOptions): Int64` | 合うセルの数（画面を動かさない） |

`TCgFindOption = (foMatchCase, foWholeCell, foInDisplay, foAllRows, foCurrentColumn, foRegExp)`
- 既定は、値の形の文字列の部分一致、大文字小文字を区別しない、見えている行だけ、`Searchable` が True の全部の列です。
- foRegExp：検索文字を正規表現として扱う（G5）。
- foInDisplay：表示用の文字列で探す。foAllRows：絞り込みで見えない行も探す（見えない行へは移らず `OnFound` だけ出す）。foCurrentColumn：今の列だけ。

### 7.4 置換
`function ReplaceAll(const AFind, ARepl: string; AOptions: TCgFindOptions): Int64`：合うセルを全部置換し、置換したセルの数を返します。
- 値の形の文字列に対して行います。見える行だけか全行かは、`foAllRows` で選びます。ikComboBox の列は、値（コード）に対して行います。
- 置換後の値がその列のデータ型として正しくないときは、そのセルは置換しません。
- 置換したセルの列が、並べ替えの列または絞り込みの条件がある列のときは、置換のあとに、並べ替えと絞り込みを1回だけかけ直します（`OnSorted`・`OnFiltered` が出ます）。ほかの列だけを置換したときは、行の並びは変わらず、かけ直しません。
- `OnCellValueChange` ではなく `OnReplaced` を1回出します。

---

## 8. CSV

- 文字コードは UTF-8、区切りは「,」、改行は CRLF。RFC 4180 の書き方です。対象は固定でない列で、行番号の列は書かない・読みません。色・書式・入力の種類・セルの設定は、CSV には入りません（値だけ）。

### 8.1 SaveToCsv
`SaveToCsv(AFileName, AHeader = True, ADisplay = False, AViewOnly = False)`
- ADisplay = False：値の形を書く（読み込みで元に戻る）。True：表示用の文字列を書く（表計算ソフトで見る用。書式で丸めた値は、読み込んでも元の細かさには戻りません）。
- AViewOnly = True：今見えている行を、今の並べ替えの順に書く。False：全部のデータ行を、データの順に書く。
- ファイルの先頭に BOM を付けます。

### 8.2 LoadFromCsv
`LoadFromCsv(AFileName, AHeader = True)`
- UTF-8 として正しくないときは、CP932（Shift_JIS）として読みます。
- セルの設定（CellStyles）は消えます。並べ替え・絞り込みの指定は残り、かけ直します。
- `Columns` があれば、列の数は変えず、多い項目は読み捨てます。見出しで `Title.Caption` は変えません。`Columns` がなければ、いちばん多い項目の数で列を作ります。
- 各項目は、列のデータ型の値の形として正しければそのまま入れ、そうでなければ変換できる場合だけ変換して入れます（できなければ文字のまま）。ikComboBox で表示の名前に合う項目は、値（コード）に直します。
- ファイルが開けないときは、例外をそのまま出し、グリッドは変わりません。

---

## 9. プロパティ・イベントの一覧

### 9.1 追加したプロパティ
| プロパティ | 型 | 既定 | 内容 |
|---|---|---|---|
| Columns | TGridColumns | | 列の設定（要素は TCgridColumn） |
| CellStyles | TCgridCellStyles | | セルごとの設定 |
| ShowHeader・ShowRowNumbers・ShowFilterRow | Boolean | 5.5 | |
| HeaderHeight・RowNumberWidth | Integer | 0 | |
| SortCaseSensitive | Boolean | False | 文字の並べ替えで、大文字小文字を区別する |
| AutoResort | Boolean | True | データが変わったとき、並べ替えをかけ直す |
| FilterDelay | Integer | 0 | 検索行を打ってから絞り込むまでの待ち（ミリ秒） |
| CopyAsDisplay | Boolean | False | コピーで、表示用の文字列を使う |
| AutoRowHeight・AutoRowHeightMaxRows | Boolean・Integer | False・10000 | 行の高さの自動調整 |
| ShowCellHint | Boolean | True | 切れて見えないセルの全文をヒントで出す |
| AllowZoom | Boolean | True | Ctrl+ホイール・Ctrl+「+」「-」での拡大・縮小を許す |
| ZoomPercent | Integer | 100 | 拡大・縮小の倍率（％、25〜400）。実行時だけ。保存されない |
| AllowColMove | Boolean | False | 見出しのドラッグで、列の入れ替えを許す（Columns があるとき） |
| AllowAutoFit | Boolean | False | 列の右の境目のダブルクリックで、列の幅を合わせる |
| ColumnMenu | Boolean | False | 見出しの右クリックで、列のメニュー（幅の自動調整・列の表示／非表示）を出す |
| AutoFitOnLoad | Boolean | False | CSV を読み込んだあと、全部の列の幅を合わせる |
| AutoFitMaxWidth | Integer | 400 | 幅の自動調整の上限（100％のとき） |
| AutoFitRows | Integer | 5000 | 幅の自動調整で測る行の数（見えている行の先頭から。0 は全部） |
| DataRowCount | Integer | | データ行の数（読むだけ） |

### 9.2 イベント
| イベント | 内容 |
|---|---|
| `OnGetCellStyle(Sender; ACol, ARow: Integer; var BackColor, FontColor: TColor; var FontStyle: TFontStyles)` | セルを描く直前。ACol・ARow は画面の行 |
| `OnDrawCellBackground(Sender; ACol, ARow: Integer; ACanvas: TCanvas; ARect: TRect; var DefaultDraw: Boolean)` | 背景色を塗ったあと、文字を描く前 |
| `OnFilter(Sender; ADataRow: Integer; var Visible: Boolean)` | 検索行の条件で残った行を、さらに隠す |
| `OnFound(Sender; ADataRow, ACol: Integer)` | 検索で合うセルが見つかったとき |
| `OnReplaced(Sender; ACount: Int64)` | ReplaceAll のあと |
| `OnSorted`・`OnFiltered(Sender)` | 並べ替え・絞り込みで見える行を作り直したあと |

### 9.3 使える標準のプロパティ・イベント
Align・AlternateColor・Anchors・BorderSpacing・BorderStyle・Color・ColCount・Constraints・DefaultColWidth・DefaultRowHeight・Enabled・FixedColor・FixedCols・FixedRows・Flat・Font・GridLineColor・GridLineStyle・Options・ParentFont・PopupMenu・RangeSelectMode・ScrollBars・ShowHint・TabOrder・TabStop・TitleFont・Visible、OnClick・OnColRowMoved・OnContextPopup・OnDblClick・OnEnter・OnExit・OnHeaderClick・OnHeaderSized・OnKeyDown・OnKeyPress・OnKeyUp・OnMouseDown・OnMouseMove・OnMouseUp・OnMouseWheel・OnPrepareCanvas・OnSelection・OnSelectCell・OnTopleftChanged・OnUTF8KeyPress。
- `Options` の既定：`goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRangeSelect, goColSizing, goSmoothScroll`。
- `RowCount` は .lfm に保存されません（データの行の数で決まります）。


### 9.4 部品から使うメソッド（TCeditGrid・TCgDBLink のような部品を作る人向け）

ふつうのアプリでは、使いません。TCgrid の上に別の部品を作るときに使います。

| 名前 | 内容 |
|---|---|
| `AddChangeListener(AProc)`・`RemoveChangeListener(AProc)` | データの変化を受ける手続き（`procedure(Sender; AKind: TCgChangeKind; ARowId: Int64) of object`）を登録・外す。同じものを 2 回足しても 1 つ |
| `NotifyChange(AKind, ARowId)` | 登録された手続きに、変化を知らせる（自分でデータを変える部品が呼ぶ） |
| `TCgChangeKind` | `gcRowAdded`（行ができた。値は続く `gcRowChanged` で入る）・`gcRowChanged`（値が変わった）・`gcRowDeleted`（消す直前。まだ読める）・`gcCleared`（全部の行を消す直前） |
| `DataColCount` | データの列の数 |
| `ColumnOf(ADataCol)` | データの列の番号から、列の設定（TCgridColumn）を返す |
| `CgValueAt(ADataRow, ADataCol)`・`CgSetValueAt(ADataRow, ADataCol, AValue)` | セルの値を読む・書く（データ行・データ列の番号） |
| `CgDisplayText(ADataRow, ADataCol)` | セルの表示用の文字（書式を通したもの） |
| `CgEffective(ADataRow, ADataCol)` | そのセルで有効な設定（列の設定をセルの設定が上書きした結果）を返す |
| `CgStyleFor(ADataRow, ADataCol, ACreate)`・`CgClearStyle(ADataRow, ADataCol)` | そのセルの設定を返す（`ACreate` が True なら作る）・消す |
---

## 10. 注意

- 行数・列数の上限は、メモリが許す範囲です（行数は整数の範囲＝約21億、列は 4096 未満）。文字列を全部メモリに持つので、使うメモリは、データの量にほぼ比例します。
- 並べ替え・絞り込みは、見える行の並びを作り直すだけで、データは動きません。実測（Windows 11）は、次のとおりです。時間は、行数にほぼ比例します。100万行程度なら、この程度の動作です。
  - 100万行×10列：並べ替え 0.2〜0.6秒、絞り込み・検索・置換 0.3〜0.4秒、CSV の読み込み 1.6秒、保存 0.3秒。
  - 100万行×20列：並べ替え 0.2〜0.6秒、絞り込み 0.3秒、検索 0.7秒、置換 0.5秒、読み込み 1.9秒、保存 0.5秒。
  - 500万行×10列：並べ替え 1.5〜4.3秒、絞り込み 1.4秒、検索 1.8秒、置換 1.6秒、読み込み 8.2秒、保存 1.5秒。
- `Cell`・`Range` などの窓は、取っておかずその場で使います。
- 設計時に .lfm へ保存されるのは、列の設定・セルの設定・表示のプロパティです。データは保存されません。
- TCgrid は表示だけの部品なので、日本語入力（IME）は受けません。TCgrid にフォーカスがあるとき、IME は無効になり、日本語を打っても何も起きません（変換候補の窓も出ません）。入力するときは、TCeditGrid を使います。
