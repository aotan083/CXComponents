# TCeditGrid 取説

- 作者：aotan083
- 日付：2026-12-02
- 版：0.5

TCeditGrid は、表（グリッド）に、**行の編集（新規登録・修正・削除・貼り付け）**を足した部品です。
この取説は、2部に分かれています。

- **第1部 デモで覚える**：住所録のデモアプリを例に、「読込・新規登録・検索・修正・削除・保管」のやり方を、コードつきで説明します。まず、ここだけ読めば使えます。
- **第2部 リファレンス**：プロパティ・メソッド・イベントの一覧です。調べたいときに引きます。

---

# 第1部 デモで覚える（住所録）

## D0. できあがるもの

デモは、`demo\Lazarus\tcEditGrid`（Lazarus で `tcEditGrid.lpi` を開いて実行）にあります。`data\sample.csv`（架空の住所録 20 件）を、起動時に読み込みます。

画面は、上にボタン（読込・新規登録・修正・削除・保管）と検索の欄、下に表（TCeditGrid）です。表の見出しの下に、検索行があります。

項目は、項番・郵便番号・住所・氏名・年齢・性別・職業・勤務地です。6つのことができます。

| やりたいこと | 操作 | コード（D2〜D7） |
|---|---|---|
| 1 読込 | [読込] ボタン | `Grid.LoadFromCsv(ファイル名)` |
| 2 新規登録 | [新規登録] ボタン、Insert キー | `Grid.BeginAdd` |
| 3 検索 | 検索行に打つ／[次を検索] | `Grid.FilterText[列] := …`・`Grid.Find(…)` |
| 4 修正 | 行を選んで F2・Enter・ダブルクリック、[修正] | `Grid.BeginEdit` |
| 5 削除 | 行を選んで Delete キー、[削除] | `Grid.DeleteSelectedRows` |
| 6 保管 | [保管] ボタン | `Grid.SaveToCsv(ファイル名)` |

---

## D1. 準備：部品を置いて、列を作る

1. 設計時のパッケージ `cxgriddsgn` をインストールし（Lazarus に入れる手順は README.md）、パレット [cx/grid] から **TCeditGrid** をフォームに置きます。名前は `Grid`、`Align` は `alClient` にします。
2. オブジェクトインスペクタの `Columns` を開き（「…」ボタン）、列を8つ作ります（コードで作るなら `Grid.Columns.Add`。`TCgrid_Usage.md` の G1 の例と同じ）。列の設定は、次のとおりです。

| 列 | Title.Caption | Width | その他の設定 |
|---|---|---|---|
| 1 | 項番 | 50 | `DataType = dtInteger`、`ReadOnly = True`（自動で振るので、打たせない） |
| 2 | 郵便番号 | 90 | `MaxLength = 8` |
| 3 | 住所 | 280 | |
| 4 | 氏名 | 110 | `Required = True`（空にできない） |
| 5 | 年齢 | 50 | `DataType = dtInteger` |
| 6 | 性別 | 70 | `InputKind = ikComboBox`、`ListOnly = True`、`Items` に `男`・`女`・`その他` |
| 7 | 職業 | 100 | `InputKind = ikComboBox`、`Items` に `会社員`・`公務員`・`自営業`・`学生`・`主婦・主夫`・`その他`（一覧にない職業も打てる） |
| 8 | 勤務地 | 170 | |

3. `Grid` の `ShowFilterRow` を `True` にします（見出しの下に、検索行が出ます）。

**列をコードで作るとき**は、こう書きます（`Columns` のエディタで作ったのと、同じ結果になります）。

```pascal
procedure TForm1.FormCreate(Sender: TObject);

  function AddColumn(const ATitle: string; AWidth: Integer;
    ADataType: TCeDataType = dtText): TCgridColumn;
  begin
    Result := TCgridColumn(Grid.Columns.Add);
    Result.Title.Caption := ATitle;
    Result.Width := AWidth;
    Result.DataType := ADataType;
  end;

begin
  AddColumn('項番', 50, dtInteger).ReadOnly := True;
  AddColumn('郵便番号', 90).MaxLength := 8;
  AddColumn('住所', 280);
  AddColumn('氏名', 110).Required := True;
  AddColumn('年齢', 50, dtInteger);
  with AddColumn('性別', 70) do
  begin
    InputKind := ikComboBox;
    ListOnly := True;
    Items.CommaText := '男,女,その他';
  end;
  with AddColumn('職業', 100) do
  begin
    InputKind := ikComboBox;
    Items.CommaText := '会社員,公務員,自営業,学生,"主婦",その他';
  end;
  AddColumn('勤務地', 170);
  Grid.ShowFilterRow := True;
end;
```

> **行と列の番号に注意**：`Grid.Cell[列, 行]` の「列」「行」は、**固定の行・列を含めた番号**です。1列目（行番号の列）が 0 なので、項番が **1**、郵便番号が **2** … です。行も、見出しが 0、検索行が 1 なので、データの最初の行は **2** です。
> 迷うときは、`Grid.DataCell[列, データ行]` を使います。データ行は、データの並びの位置で、**0 から**数え、並べ替え・絞り込みで変わりません。（列は、同じ番号）
> ```pascal
> Grid.DataCell[5, 0].Value := '30';        // 先頭のデータの、年齢（列5）を 30 にする
> N := Grid.DataCell[4, 0].Value;           // 先頭のデータの、氏名
> ```

---

## D2. 読込

```pascal
procedure TForm1.LoadFile(const AFileName: string);
begin
  Grid.LoadFromCsv(AFileName);        // 1行目は見出し行として読み飛ばす
  FFileName := AFileName;
  LabelInfo.Caption := IntToStr(Grid.DataRowCount) + ' 件';
end;

procedure TForm1.BtnLoadClick(Sender: TObject);
begin
  if OpenDialog1.Execute then LoadFile(OpenDialog1.FileName);
end;
```

- CSV は、UTF-8（BOM があってもなくても可）です。UTF-8 でないときは、Shift_JIS（CP932）として読みます。
- `Columns` を作ってあれば、列の数は変わりません（CSV の項目が多いときは、読み捨てます）。見出し（1行目）は、列の見出しを変えません。
- 100万行程度で、1〜2秒で読めます。ファイルが開けないときは例外が出て、表は変わりません。

---

## D3. 新規登録

[新規登録] ボタンを押すか、表で **Insert キー**を押します。一番下に、黄色い入力中の行が出ます。

```pascal
procedure TForm1.BtnAddClick(Sender: TObject);
begin
  if Grid.BeginAdd then                              // 入力中の新しい行を出す
    Grid.EditValue[1] := IntToStr(NextNo);           // 項番は、自動で振る
end;

function TForm1.NextNo: Integer;                     // 今の項番の最大 ＋ 1
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Grid.DataRowCount - 1 do
    if Grid.DataCell[1, I].AsInteger > Result then Result := Grid.DataCell[1, I].AsInteger;
  Inc(Result);
end;
```

入力のしかた：

| キー | 動き |
|---|---|
| Tab・Shift+Tab | 次・前のセルへ |
| **Enter** | **この行を確定する**（表に足される） |
| **Esc** | **取り消す**（何も変わらない） |
| ▼ のボタン、F4 | 性別・職業の一覧を開く |

- 確定するまで、表のデータは変わりません。
- 「氏名」が空のままだと、確定できません（`Required` の列）。型に合わない値（年齢に「abc」など）も、確定できません。

### 確定の前に、自分で検査する（OnValidateRow）

郵便番号は数字とハイフンだけ、年齢は 0〜150 にします。`OnValidateRow` イベントに書きます。

```pascal
procedure TForm1.GridValidateRow(Sender: TObject; ADataRow: Integer; AIsNew: Boolean;
  const AValues: TStringArray; var Ok: Boolean; var ErrCol: Integer);
var
  Age, I: Integer;
begin
  // AValues[0] が 項番、AValues[1] が 郵便番号 …（データ列の順。0 から）
  for I := 1 to Length(AValues[1]) do
    if not (AValues[1][I] in ['0'..'9', '-']) then
    begin
      ShowMessage('郵便番号は、数字とハイフンで入力してください。');
      Ok := False;          // 確定をやめて、
      ErrCol := 2;          // 郵便番号のセル（グリッドの列 2）へ戻る
      Exit;
    end;
  if AValues[4] <> '' then
  begin
    Age := StrToIntDef(AValues[4], -1);
    if (Age < 0) or (Age > 150) then
    begin
      ShowMessage('年齢は、0〜150 で入力してください。');
      Ok := False;
      ErrCol := 5;
    end;
  end;
end;
```

確定したあと（新規登録・修正のどちらでも）に何かしたいときは `OnCommitted` です（デモでは、件数の表示を更新しています）。

---

## D4. 検索

検索には、2つのやり方があります。

**① 検索行で絞り込む**（見出しの下の行）
検索行のセルをクリックして打ち、Enter（または Tab）を押すと、条件に合う行だけが残ります。複数の列に打つと、全部に合う行だけが残ります。条件を消すと、元に戻ります。

| 列 | 打ち方 | 例 |
|---|---|---|
| 住所・氏名など（文字） | 含む文字。先頭に `=` で完全一致、`^` で前方一致 | `横浜`、`=佐藤 太郎` |
| 年齢（数値） | `>=40`、`<30`、`30~39`（範囲） | `>=60` |
| 性別（一覧） | 表示の名前の一部 | `女` |

コードからも、同じことができます。

```pascal
Grid.FilterText[3] := '横浜';         // 住所（列3）に「横浜」を含む行だけ
Grid.FilterText[5] := '>=40';         // 年齢が40以上（住所の条件との AND）
Grid.ClearFilter;                     // 全部の条件を消す
```

**② 「次を検索」で、セルを順にたどる**（絞り込まない）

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

- 並べ替えは、**見出しをクリック**します（▲昇順 → ▼降順 → なし）。Shift+クリックで、2つ目以降の列も指定できます。年齢は数の大小で、氏名は文字の順で並びます。空のセルは、昇順・降順のどちらでも最後です。
- まとめて置き換えるとき：`Grid.ReplaceAll('東京都', '東京', [])`（置き換えたセルの数を返します）。

---

## D5. 修正

直したい行を選んで、**F2**・**Enter**・**ダブルクリック**のどれか（または [修正] ボタン）で、その行が入力中になります。新規登録と、同じ操作です（Tab で移動、Enter で確定、Esc で取り消し）。

```pascal
procedure TForm1.BtnEditClick(Sender: TObject);
begin
  Grid.BeginEdit;                     // 今の行の編集を始める
end;
```

- 編集中に、ほかの行をクリックすると、**確定して移ります**（確定できないときは、移りません）。「取り消して移る」「移らない」にしたいときは、`LeaveRowAction` で変えます。
- 項番の列は `ReadOnly` なので、灰色のまま、打てません。

---

## D6. 削除

行番号をクリックして行を選び（Shift+クリックで複数行）、**Delete キー**、または [削除] ボタンです。

```pascal
procedure TForm1.BtnDeleteClick(Sender: TObject);
begin
  Grid.DeleteSelectedRows;            // 選んでいる行を消す
  LabelInfo.Caption := IntToStr(Grid.DataRowCount) + ' 件';
end;

procedure TForm1.GridBeforeDelete(Sender: TObject; ACount: Integer; var Allow: Boolean);
begin
  Allow := MessageDlg('削除', IntToStr(ACount) + ' 件を削除します。よろしいですか？',
    mtConfirmation, [mbYes, mbNo], 0) = mrYes;       // 確認して、「いいえ」なら消さない
end;
```

---

## D7. 保管

```pascal
procedure TForm1.BtnSaveClick(Sender: TObject);
begin
  if Grid.Editing then Grid.CommitEdit;     // 編集中の行があれば、先に確定する
  if Grid.Editing then Exit;                // 確定できなかったときは、保管しない
  if SaveDialog1.Execute then
    Grid.SaveToCsv(SaveDialog1.FileName);   // 全部の行を、データの順に保管する
end;
```

- 見出しを含めて、UTF-8（BOM つき）の CSV に書きます。そのまま Excel で開けます。
- 今、絞り込んで見えている行だけを、見えている順に保管したいときは、`Grid.SaveToCsv(ファイル名, True, False, True)` です。
- 表計算ソフトで見るために、日付や金額を「表示の形」（`2026/12/01`、`¥1,200`）で書きたいときは、3つ目の引数を True にします。（読み込み直すと、細かい値は戻らないことがあります）

---

## D8. 入力の種類のレシピ

列の `InputKind` を決めるだけで、入力のしかたが変わります。コードは、列を作るときに書きます。

| やりたいこと | 列の設定 |
|---|---|
| 一覧から選ぶ（性別など） | `InputKind := ikComboBox; ListOnly := True; Items.CommaText := '男,女';` |
| 一覧から選ぶ、コードと名前を分ける | `Items.Add('13=東京'); Items.Add('27=大阪');`（表に出るのは名前、データに入るのはコード） |
| チェックを付ける | `DataType := dtBoolean; InputKind := ikCheck;`（クリック・Space で、行を編集しなくても切り替わる） |
| 1つだけ選ぶ（ラジオ） | `DataType := dtBoolean; InputKind := ikRadio;`（列の中で1つだけ ON。`RadioGroupBy := rgRow` なら、行の中で1つだけ） |
| 日付を選ぶ | `DataType := dtDate; InputKind := ikDate;`（[…] で日付の画面が開く。打つこともできる） |
| 日付の期間を選ぶ | `DataType := dtText; InputKind := ikDateRange;`（値は `2026-12-01~2026-12-31`） |
| 色を選ぶ | `InputKind := ikColor;`（値は `#RRGGBB`） |
| ファイル・フォルダーを選ぶ | `InputKind := ikFile; Filter := '画像|*.png;*.jpg|すべて|*.*';`／`InputKind := ikFolder;` |
| 自分の画面で選ぶ | `InputKind := ikButton;` ＋ `OnCellButtonClick`（下） |
| 必ず入れさせる | `Required := True;` |
| 新しい行の初めの値 | `DefaultValue := '会社員';` |

自分の画面で選ぶ（`ikButton`）：

```pascal
procedure TForm1.GridCellButtonClick(Sender: TObject; ADataRow, ACol: Integer;
  var AValue: string; var Accepted: Boolean);
begin
  // AValue に、今の値が入っている。選んだ値を入れて、Accepted を True にする
  if FormPickAddress.Execute(AValue) then Accepted := True;
end;
```

---

## D9. よくある質問

**Q. F2 を押しても、編集が始まりません。**
次を確かめてください：`ReadOnly` が False か、`AllowEdit` が True か、`EditTriggers` に `etF2` が入っているか。編集する行を選んであるか（見出し・検索行・行番号は、編集できません）。すでに別の行が編集中のときも、始まりません（先に Enter か Esc）。

**Q. Enter を押しても、確定されません。**
入力が正しくないと、確定されず、その列に戻ります。`Required` の列が空、年齢に数字以外、一覧のみ（`ListOnly`）の列に一覧にない値、`OnValidateRow` で `Ok := False`、などです。理由を知りたいときは、`OnInvalidInput` イベントを使います。

**Q. プログラムから、値を直接書きたい。**
`Grid.DataCell[列, データ行].Value := '…'` と書けば、そのまま書けます（検査・ReadOnly・イベントなし）。たくさん書くときは、`Grid.BeginUpdate;` と `Grid.EndUpdate;` で囲んでください（囲まないと、書くたびに並べ替え・絞り込みをやり直して、遅くなります）。

**Q. 行を追加したい（プログラムから）。**
```pascal
R := Grid.AddDataRow;                  // 空の行を、データの最後に足す。戻り値はデータ行
Grid.DataCell[4, R].Value := '山田 太郎';
```

**Q. 数字が `######` と出ます。**
列の幅が足りません。数値・日付は、途中で切らずに、入らないときは `#` で埋めます。列を広げてください。

**Q. 条件によって、色を付けたい（例：60歳以上は赤）。**
```pascal
procedure TForm1.GridGetCellStyle(Sender: TObject; ACol, ARow: Integer;
  var BackColor, FontColor: TColor; var FontStyle: TFontStyles);
begin
  if (ACol = 5) and (StrToIntDef(Grid.Cell[ACol, ARow].Value, 0) >= 60) then
    BackColor := $CCCCFF;
end;
```
固定の色なら、`Grid.Cell[3, 4].Color := clYellow;`、列全体なら、列の `CellColor` です。

**Q. 編集中の行の部品が、スクロールすると消えます。**
セルが一部しか見えないときは、隠れます。スクロールして、セル全体が見えるようにしてください。

**Q. 行数が多くても使えますか？**
使えます。表示・並べ替え・検索・読み込みは、100万行程度なら 1〜2 秒です。編集は、1行ずつなので、行数に関係なく速いです。行数の上限は、メモリが許す範囲です（TCgrid_Usage.md の「注意」に、実測があります）。

---

# 第2部 リファレンス

ここから先は、一覧表です。調べたいことがあるときに引いてください。TCgrid の機能（表示・検索・並べ替え・CSV・窓など）は、TCgrid_Usage.md にあります。

## 1. 概要

TCgrid（TCgrid_Usage.md）に、**行の編集（更新・追加・削除・貼り付け）**を足したグリッドです。表示・検索・絞り込み・並べ替え・置換・CSV・選択・窓（`Cell[x, y]` など）は、TCgrid と同じです。ここでは、TCeditGrid で足したものだけを書きます。

| 項目 | 内容 |
|---|---|
| クラス名 | TCeditGrid |
| ユニット名 | uCeditGrid.pas |
| 継承元 | TCgrid（uCgrid.pas） |
| パレット | パレット [cx/grid]（パッケージは cxgrid・設計時は cxgriddsgn） |
| 環境 | Windows 11、Lazarus 5.0 以降（4.8 以前は対象外）、FPC 3.2.2 |
| 必要なパッケージ | cxgrid（DateTimeCtrls は cxgrid が要求します） |
| データベース | TCgDBLink でつなぐ（データベースの表を出し、確定・削除した行を書き戻す。TCgDBLink_Usage.md） |

- 行を「編集中」にすると、その行のセルが、列ごとの入力の部品に変わります。Enter で、まとめて確定します。
- 編集中の値は「下書き」に持ちます。**確定するまで、データ・並べ替え・絞り込みは変わりません。**取り消せば、何も変わりません。
- 入力の部品は、列ごとに設計時に決めます（`TCgridColumn` の `InputKind` など）。実行時には決め直せません。
- セルの中で、行を編集中にしないで直接文字を打つことはできません（ラジオ・チェックだけは直接 ON/OFF できます。4章）。
- 入力の検査・書式・文字の種類・桁数・IME の切り替えは、TCedit のものを使います。

---

## 2. 行の編集の流れ

### 2.1 編集を始める
| 操作 | 動き |
|---|---|
| F2・Enter・ダブルクリック（`EditTriggers` で選ぶ） | 今の行の編集を始める。クリックしたセル（または今のセル）にフォーカスが入る |
| 日本語入力（IME）で打ち始める | セルを選んだだけの状態で日本語を打つと、そのセルの編集が始まり、確定した文字が入る（セルの元の内容は置き換わる）。変換中の文字と候補の窓は、そのセルの位置に出る。文字を打ち込む列（`InputKind` が `ikEdit`）だけ。続きは、そのまま打てる。Enter で確定 |
| Insert キー・`BeginAdd` | 新しい行の編集を始める |
| Ctrl+Insert | 今の行をコピーして、新しい行の編集を始める |

始められないのは、次のときです：`ReadOnly` が True、`AllowEdit`（追加は `AllowAdd`）が False、固定セル、`OnBeginEdit` で `Allow` を False にした、すでに別の行が編集中。

- 編集を始めた行は、RowId を覚えます。並べ替え・絞り込みで行の位置が変わっても、同じ行を指します。
- 編集中の行は、グリッドの同じ位置に見えます。確定・取り消しするまで、並べ替え・絞り込みをかけ直しません（行が動きません）。

### 2.2 編集中の見え方
- 編集中の行のセルは、列ごとに、入力の部品（3章）に変わります。行全体に `EditRowColor`（既定は薄い黄）を塗ります。
- ReadOnly の列・セル（列の `ReadOnly`、セルの設定の `ReadOnly`）は、入力の部品にならず、灰色の文字で表示のままです。
- 部品は、スクロール・列幅の変更・並べ替えに合わせて、セルの位置に付いてきます。セルが一部しか見えないときは、隠れます。

### 2.3 編集中の操作
| キー・操作 | 動き |
|---|---|
| Tab・Shift+Tab | 行の中の次・前の入力できるセルへ（最後の次は最初へ）。動く前に、そのセルを確定する |
| Enter | **行を確定する**（`CommitEdit`） |
| Esc | **行の編集を取り消す**（`CancelEdit`） |
| ほかの行をクリック・矢印で動く | `LeaveRowAction` に従う（既定 lraCommit：確定して移る。確定できなければ移らない） |
| ←・→・Home・End | 入力の部品の中で動く（TCedit のとおり） |
| ↑・↓ | 何もしない（行を移らない） |
| F4・Alt+↓ | ▼・[…] の画面を開く |
| Space | ラジオ・チェックのセルで ON/OFF を切り替える |

### 2.4 新しい行を足す（BeginAdd）
`function BeginAdd(ACopyFromDataRow: Integer = -1; AInsertAt: Integer = -1): Boolean`
- 新しい行（下書きだけで、まだデータに入っていない）を、グリッドの一番下に足して見せ、編集を始めます。
- 初めの値：コピー元（`ACopyFromDataRow` が 0 以上）があれば、その行の値。なければ、列の `DefaultValue`。
- 確定したとき、データに入る位置は、`AInsertAt` が −1 ならデータの最後、0 以上ならそのデータ行の位置（その位置の前）です。そのあと、並べ替え・絞り込みがかかります。
- 取り消せば、下書きは消え、データは変わりません。

### 2.5 確定（CommitEdit）
`function CommitEdit: Boolean`（True は、確定できたこと）
1. 編集中のセルを、TCedit の確定で確定します。できなければ、そのセルに戻り、False。
2. 全セルの値を調べます：データ型として正しいか、`Required` の列が空でないか、一覧のみ（`ListOnly`）の一覧にあるか、色が `#RRGGBB` か、期間が正しく From ≦ To か。正しくなければ、`OnInvalidInput` を出し（`Required` の空は、`AText` が空で出る）、最初の悪いセルに戻り、False。`OnInvalidInput` で `Accept` を True にすると、その値を受け入れます。
3. `OnValidateRow`（行全体の検査）を出します。`Ok` が False なら、`ErrCol` のセルに戻り、False。
4. `OnBeforeCommit` を出します。`Allow` が False なら、False（編集は続く）。
5. 書き込みます。既存の行は上書き、新しい行は追加（または `AInsertAt` の位置）。ラジオが ON になった行があれば、同じ範囲のほかのセルを OFF にします（4章）。
6. 編集を終え（部品を隠す）、並べ替え・絞り込みをかけ直します。行が見えるなら、その行を選びます。
7. 値が変わった列ごとに `OnCellValueChange`、そのあと `OnCommitted` を出します。
- 値が何も変わっていなければ、データは書き換えず（並べ替え・絞り込みもかけ直さず）、`OnCommitted` だけ出します。

### 2.6 取り消し（CancelEdit）
`procedure CancelEdit`：下書きを捨て、編集を終えます。データ・並べ替え・絞り込みは変わりません。`OnCancelEdit` を出します。

### 2.7 行の削除
- Delete キー（編集中でないとき）・`DeleteSelectedRows`：選んでいる行を消します。`AllowDelete` が False か `ReadOnly` なら何もしません。消す前に `OnBeforeDelete` を出します（確認の画面を出せます）。
- 編集中は消しません。

---

## 3. 入力の部品（InputKind）

入力の種類と、編集中のセルの部品です。できあがる値は、そのセルのデータ型の値の形です。

| InputKind | 編集中のセルの部品 | 合うデータ型 | 値 |
|---|---|---|---|
| ikEdit | TCedit で打つ | すべて | データ型の値の形 |
| ikRadio | 丸。クリック・Space で ON | dtBoolean | `1` / `0` |
| ikCheck | チェック。クリック・Space で反転 | dtBoolean | `1` / `0` |
| ikComboBox | TCedit ＋ ▼。一覧から選ぶ。打つこともできる（`ListOnly` が False のとき） | すべて | 選んだ項目の値（コード） |
| ikButton | TCedit（表示だけ）＋ […]。押すと `OnCellButtonClick` | すべて | アプリが返した値 |
| ikColor | TCedit ＋ […]（色の選択） | dtText | `#RRGGBB` |
| ikFolder | TCedit ＋ […]（フォルダーの選択） | dtText | フォルダーのパス |
| ikFile | TCedit ＋ […]（ファイルの選択。`Filter` を使う） | dtText | ファイルのパス |
| ikDate・ikTime・ikDateTime | TCedit ＋ […]（日付・時間・日時の選択） | dtDate・dtTime・dtDateTime | `yyyy-mm-dd`・`hh:nn:ss`・`yyyy-mm-dd hh:nn:ss` |
| ikDateRange・ikTimeRange・ikDateTimeRange | TCedit（表示だけ）＋ […]（From と To の選択） | dtText | `From~To` |

- 入力の種類とデータ型が合わないときは、ikEdit として扱います（期間は、データ型を dtText にします）。
- 「選ぶ」入力の TCedit は、打って入れることもできます（ikComboBox は `ListOnly` が False のとき）。ikButton・期間の入力は、表示だけです。
- 選ぶ画面（一覧・色・フォルダー・ファイル・日付・期間）は、今の値から始めます。キャンセルなら値は変わらず、OK で下書きに入ります（確定ではありません）。期間の画面は、To が From より前なら OK を押せません。
- ikFile の `Filter` は、TOpenDialog の Filter と同じです（例：`画像|*.png;*.jpg|すべて|*.*`）。
- 部品は、列ごとに1つだけ作って使い回します（行の数に比例しません）。

---

## 4. ラジオ・チェック

- ikRadio の「1つだけ ON」の範囲は、列の `RadioGroupBy` で決めます。
  - rgColumn：同じ列の中で1つだけ ON。
  - rgRow：同じ行の（rgRow の）ラジオのセルの中で1つだけ ON。
  - ON のセルをクリックしても OFF にはなりません。範囲の中が全部 OFF の状態もあります。
- ikCheck は、セルごとに独立です。
- **QuickToggle**（既定 True）：True のとき、ラジオ・チェックのセルは、**行を編集中にしなくても、クリック・Space で直接 ON/OFF できます。**その場でデータを更新します（並べ替え・絞り込みもかけ直します）。ほかの行が編集中のときは、直接は変えません。`ReadOnly` のときは、変えません。
- ラジオ・チェックを切り替えて値が変わったセルごとに、`OnCellValueChange` が出ます。

| メソッド | 内容 |
|---|---|
| `function RadioRow(ACol: Integer): Integer` | rgColumn の列で ON のデータ行（なければ −1） |
| `function RadioCol(ADataRow: Integer): Integer` | rgRow の行で ON の列（グリッドの列。なければ −1） |
| `procedure CheckAll(ACol: Integer; AOn: Boolean)` | 列の全データ行を、ON/OFF にする |
| `function CheckedRows(ACol: Integer): TIntegerDynArray` | ON のデータ行の並び |

---

## 5. 貼り付け・切り取り

`function PasteFromClipboard: Int64`（Ctrl+V・Shift+Insert。編集中でないときだけ）：貼ったセルの数を返します。
- クリップボードの文字列を、タブ区切り・改行区切りの表として読みます（表計算ソフトのコピーと同じ）。
- 貼る位置は、選んでいる範囲の左上のセルです。画面の行の順に、右・下へ貼ります。
- 値は、列ごとに、値の形に直します。変換できないセル、ReadOnly の列・セルは、貼りません（`OnPasted` で数を知らせます）。ikComboBox の列は、表示の名前に合えばコードに直します。
- コピーした値が1つだけで、選んでいる範囲が複数のセルのときは、範囲の全部に同じ値を貼ります。
- 貼る行が、見えている最後の行を超えるとき：`AppendOnPaste` が True なら、足りない行を足します（列の `DefaultValue` を初めの値にします）。False なら、超えた分は捨てます。
- 全体を1回の更新として行い、並べ替え・絞り込みのかけ直しは最後に1回です。`OnBeforePaste` で止められます。値が変わったセルごとの `OnCellValueChange` は出しません。

`function CutToClipboard: Int64`（Ctrl+X。編集中でないときだけ）：選んでいる範囲をクリップボードへコピーして、書き換えてよいセルを空にします。空にしたセルの数を返します。
- 空にしないセル：ReadOnly の列・セル、ラジオ・チェックの列、`Required`（必須）の列。もともと空のセルも数えません。空にしなかった数は、`OnCut` の `ASkipped` で分かります。
- 表が `ReadOnly`、または `AllowEdit` が False のときは、コピーだけで、空にしません。
- `OnBeforeCut` で、空にするのを止められます（コピーは済んでいます）。
- 行を編集中の Ctrl+X は、入力欄の中の選んだ文字を切り取ります（Windows 標準の動き。Ctrl+C・Ctrl+V も同じ）。

### セルの右クリックのメニュー

`CellMenu` を True にすると、データ行のセルを右クリックしたときに、メニューが出ます。Excel のセルのメニューに近い使い方ができます。

| 項目 | 動き | 使える条件 | キー |
|---|---|---|---|
| 切り取り | `CutToClipboard` | ReadOnly でない・AllowEdit が True | Ctrl+X |
| コピー | 選んだ範囲をクリップボードへ | いつでも | Ctrl+C |
| 貼り付け | `PasteFromClipboard` | ReadOnly でない・AllowEdit が True・クリップボードに文字がある | Ctrl+V |
| 内容のクリア | `ClearSelectedCells` | ReadOnly でない・AllowEdit が True | |
| 行の編集 | `BeginEdit` | ReadOnly でない・AllowEdit が True・データ行 | F2 |
| 新規登録 | `BeginAdd` | ReadOnly でない・AllowAdd が True | Insert |
| この行をコピーして新規登録 | `BeginAdd(今の行)` | 新規登録と同じ・データ行 | Ctrl+Insert |
| 行の削除 | `DeleteSelectedRows` | ReadOnly でない・AllowDelete が True・データ行 | Delete |

- 右クリックしたセルが、選んでいる範囲の外なら、そのセルだけを選んでから、メニューを出します。範囲の中を右クリックしたときは、選びを変えません。
- 使えない項目は、灰色になります。
- 行を編集中は、メニューを出しません（入力欄の中では、Windows 標準のメニューが出ます）。
- `PopupMenu` を設定しているときは、そちらを優先し、このメニューは出しません。
- 見出しの右クリックのメニュー（列の幅・列の表示／非表示）は、TCgrid の `ColumnMenu` です。

`function ClearSelectedCells: Int64`：選んでいる範囲の、書き換えてよいセルを空にします（クリップボードは使いません）。空にしたセルの数を返します。空にしないセルと、`OnBeforeCut`・`OnCut` は、切り取りと同じです。編集中・ReadOnly・AllowEdit が False のときは、何もしません。

---

## 6. プロパティ・メソッド・イベント

### 6.1 プロパティ
| プロパティ | 型 | 既定 | 内容 |
|---|---|---|---|
| ReadOnly | Boolean | False | True のとき、編集・追加・削除・貼り付け・QuickToggle ができない |
| AllowEdit・AllowAdd・AllowDelete | Boolean | True | 更新・追加・削除を許す |
| EditTriggers | TCgEditTriggers | [etDblClick, etEnter, etF2] | 編集を始める操作 |
| LeaveRowAction | TCgLeaveRowAction | lraCommit | 編集中の行から、ほかの行へ移ろうとしたときの動き（lraCommit 確定して移る・lraCancel 取り消して移る・lraStay 移らない） |
| QuickToggle | Boolean | True | ラジオ・チェックを、行の編集なしで直接 ON/OFF する |
| AppendOnPaste | Boolean | False | 貼り付けで、足りない行を足す |
| CellMenu | Boolean | False | データ行のセルの右クリックで、メニューを出す |
| EditRowColor | TColor | $CCFFFF | 編集中の行の背景色 |
| Editing | Boolean | | 行を編集中か（読むだけ） |
| EditingRowId | Int64 | | 編集中の行の RowId（新しい行は −1。読むだけ） |
| EditingIsNew | Boolean | | 編集中が新しい行か（読むだけ） |
| EditCol | Integer | | 編集中のセルの列（グリッドの列。なければ −1。読むだけ） |
| EditValue[ACol] | string | | 編集中の行の、列 ACol（グリッドの列）の下書きの値（値の形。編集中だけ読み書きできる） |

TCgrid の `Columns` に、列ごとの `DefaultValue`・`Required`・`ListOnly`・`RadioGroupBy`・`Filter` などがあります（TCgrid_Usage.md 2章）。

### 6.2 メソッド
| メソッド | 内容 |
|---|---|
| `function BeginEdit(ADataRow: Integer = -1): Boolean` | 行の編集を始める（−1 は今の行） |
| `function BeginAdd(ACopyFromDataRow: Integer = -1; AInsertAt: Integer = -1): Boolean` | 新しい行の編集を始める |
| `function CommitEdit: Boolean` | 行を確定する |
| `procedure CancelEdit` | 行の編集を取り消す |
| `procedure DeleteSelectedRows` | 選んでいる行を消す（`AllowDelete`・`OnBeforeDelete` に従う） |
| `function PasteFromClipboard: Int64` | 貼り付け |
| `function ClearSelectedCells: Int64` | 内容のクリア（書き換えてよいセルを空にする。クリップボードは使わない） |
| `function CutToClipboard: Int64` | 切り取り（コピーして、書き換えてよいセルを空にする） |
| `RadioRow`・`RadioCol`・`CheckAll`・`CheckedRows` | 4章 |

### 6.3 イベント
| イベント | 型 | 内容 |
|---|---|---|
| OnBeginEdit | `(Sender; ADataRow: Integer; AIsNew: Boolean; var Allow: Boolean)` | 編集を始める前。Allow を False にすると始めない（新しい行は ADataRow が −1） |
| OnValidateRow | `(Sender; ADataRow: Integer; AIsNew: Boolean; const AValues: TStringArray; var Ok: Boolean; var ErrCol: Integer)` | 確定の前の行全体の検査。AValues は下書きの値（値の形）。ErrCol はグリッドの列 |
| OnBeforeCommit | `(Sender; ADataRow: Integer; AIsNew: Boolean; var Allow: Boolean)` | 書き込む直前。確認の画面などに使う |
| OnCommitted | `(Sender; ADataRow: Integer; AIsNew: Boolean)` | 確定したあと（新しい行は、足した位置のデータ行） |
| OnCancelEdit | `(Sender)` | 取り消したあと |
| OnCellValueChange | `(Sender; ADataRow, ACol: Integer)` | 確定・QuickToggle・ラジオの切り替えで、セルの値が変わったあと。ACol はグリッドの列。窓（`Cell[]`）への書き込みでは出ない |
| OnInvalidInput | `(Sender; ADataRow, ACol: Integer; const AText: string; var Accept: Boolean)` | 値の形にできなかった・`Required` の空のとき |
| OnCellButtonClick | `(Sender; ADataRow, ACol: Integer; var AValue: string; var Accepted: Boolean)` | ikButton の […]。アプリが自分の画面で選び、AValue に値を入れ、Accepted を True にする（AValue には今の下書きの値が入っている） |
| OnBeforeDelete | `(Sender; ACount: Integer; var Allow: Boolean)` | 行を消す前 |
| OnBeforePaste | `(Sender; var Allow: Boolean)` | 貼り付けの前 |
| OnPasted | `(Sender; APasted, ASkipped: Int64)` | 貼り付けのあと |
| OnBeforeCut | `(Sender; var Allow: Boolean)` | 切り取りで、空にする前（コピーのあと） |
| OnCut | `(Sender; ACleared, ASkipped: Int64)` | 切り取りで、空にしたあと |

---

## 7. 注意

- 編集中の行があるあいだは、列の入れ替え（`MoveCol`・見出しのドラッグ）はできません（`MoveCol` は False）。確定か取り消しのあとで入れ替えてください。列の幅の自動調整・表示／非表示は、編集中でも使えます。
- 編集中の行の部品は、グリッドの子の部品として置かれます。編集中に行を削除・並べ替えるプログラムを書くときは、先に `CommitEdit` か `CancelEdit` で編集を終えてください。
- 持たないもの：元に戻す・やり直し、行の編集なしでのセルの中の直接入力（ラジオ・チェックを除く）、列の入力の部品を実行時に決め直す操作。
