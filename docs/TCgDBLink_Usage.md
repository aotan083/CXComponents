# TCgDBLink 取説

- 作者：aotan083
- 日付：2026-12-08
- 版：0.1

---

## 0. 概要

データベースの表（TDataSet）を、TCeditGrid・TCgrid につなぐ、見えない部品です。

| 項目 | 内容 |
|---|---|
| クラス名 | TCgDBLink（親：TComponent） |
| ユニット名 | uCgDBLink.pas |
| パッケージ | cxgrid（実行時）・cxgriddsgn（パレット登録。パレット cx/grid） |
| 例外 | ECgDBLink |
| 型 | TCgDBLinkOption・TCgDBLinkOptions・TCgDBWriteMode・TCgDBErrorAction・TCgDBErrorEvent |

TSQLQuery・TBufDataset など、TDataSet ならつなげます。TCsheet 用は TCsDBLink（TCsheet_Usage.md）です。

---

## 1. データベースの入力画面を、ノーコードで作る

### 1.1 TCgDBLink がすること

TCgDBLink は、**データベースの表を TCeditGrid に出し、利用者が修正したデータを、データベースへ書き戻す**、見えない部品です。

- **読む**：DataSet の全部の行を、グリッドに出します。列は、列の **FieldName** でフィールドと結びます。
- **書く**：利用者が行を**確定**する・**貼り付ける**・**消す**と、その行だけを DataSet に書きます（Edit・Post、Append・Post、Delete）。
- **データベースへ送る**：DataSet が SQLdb の **TSQLQuery** なら、書いたあとに ApplyUpdates と、トランザクションの CommitRetaining までします。
- **キーを書き戻す**：新しい行を足すと、データベースが付けた番号（自動の番号のキー）を、グリッドの行に書き戻します。

入力の検査（データ型・桁・必須・一覧からの選択）は、TCeditGrid が、確定の前にします。検査を通った値だけが、データベースへ行きます。**ここが、標準の TDBGrid より優れた点です**。

**なぜ、TDataSet を相手にするか**：Lazarus のデータベースの部品（SQLdb・ZeosLib・TBufDataset など）は、どれも TDataSet です。TDataSet を相手にすれば、データベースの種類（SQLite・PostgreSQL・MySQL・Firebird など）によらず、同じ置き方で使えます。

**なぜ、TDataSource を使わないか**：TDataSource は、「今の 1 行」を画面と DataSet で合わせる仕組みです。TCeditGrid は全部の行を自分で持ち、並べ替え・絞り込みも自分でするので、「今の 1 行」を合わせる必要がありません。読んで、変わった行だけを書く形のほうが、速く、並べ替えても行がずれません。

### 1.2 置き方（コードを書かない）

フォームに、次の部品を置き、オブジェクトインスペクタで決めます。SQLite の例です。

| 部品（パレット） | 決めるプロパティ |
|---|---|
| TSQLite3Connection（SQLdb） | DatabaseName：データベースのファイル。Transaction：下の TSQLTransaction |
| TSQLTransaction（SQLdb） | DataBase：上の接続 |
| TSQLQuery（SQLdb） | DataBase・Transaction：上の 2 つ。SQL：`select ... from 表 order by キー` |
| TCeditGrid（cx/grid） | Align：alClient など。Columns：列（1.3） |
| TCgDBLink（cx/grid） | DataSet：上の TSQLQuery。Grid：上の TCeditGrid。KeyField：主キーのフィールド。**Active：True** |

これで、フォームを開くと、データベースの表が出ます。利用者は、行をダブルクリック（Enter・F2）して直し、Enter で確定すると、データベースに書かれます。

ボタンを付けるなら、組み込みの操作を 1 行で呼ぶだけです。

| ボタン | 呼ぶもの |
|---|---|
| 追加 | `Grid.BeginAdd` |
| 削除 | `Grid.DeleteSelectedRows` |
| 読み直す | `Link.Load` |

### 1.3 列とフィールドを結ぶ

列（Columns）の **FieldName** に、フィールドの名前を入れます。大文字・小文字は区別しません。

- **結ばない列**（FieldName が空）は、データベースとは関係のない列になります。読まず、書きません。メモ欄などに使えます。
- **列の順と、フィールドの順は、違ってかまいません**。一部のフィールドだけを出すこともできます。利用者が列を入れ替えても、同じフィールドに書きます。
- **FieldName を持つ列が 1 つもなければ**、TCgDBLink が、フィールドから列を作ります（試しに出すときに便利です）。作る列は、次のとおりです。

| フィールドの型 | 列のデータ型 | ほかに決めること |
|---|---|---|
| 文字 | 文字（dtText） | 桁（MaxLength）＝フィールドの長さ |
| 整数・自動の番号 | 整数（dtInteger） | 自動の番号は、読み取りだけ（ReadOnly） |
| 小数 | 小数（dtFloat） | |
| 金額・BCD | 金額（dtCurrency） | |
| 日付・時刻・日時 | 日付・時刻・日時 | |
| 真偽 | 真偽（dtBoolean） | 入力はチェック（ikCheck） |

どの列でも、フィールドが読み取りだけなら ReadOnly、必須（Required）ならその列も必須にします。見出しは、フィールドの DisplayLabel です。BLOB（画像など）と、Visible が False のフィールドは、列にしません。

自分で列を作るときも、データ型は、フィールドに合わせて決めます。**自動の番号のキーの列は、ReadOnly にします**（データベースが付けるので）。

### 1.4 いつ書くか（WriteMode）

| WriteMode | 書くとき | 向いている画面 |
|---|---|---|
| gwImmediate（既定） | 行を確定する・貼り付ける・消すたびに、その操作のぶんを書く | ふつうの入力画面。利用者は「保存」を押さなくてよい |
| gwOnApply | アプリが `Link.Apply` を呼んだときに、まとめて書く | 「保存」ボタンで、まとめて送りたい画面 |

すぐに書く形でも、行を確定した瞬間ではなく、**その操作が終わって、メッセージの処理に戻ったとき**に書きます。貼り付けで 100 行が変わっても、1 回でまとめて書くためです。

### 1.5 データベースへ送る（Options の goAutoApply）

SQLdb の TSQLQuery は、Post しただけでは、データベースへ送りません（ApplyUpdates と Commit が要ります）。**goAutoApply**（既定で入っています）は、書いたあとに、これを TCgDBLink がします。

- DataSet が **TSQLQuery** なら、ApplyUpdates をし、トランザクションが TSQLTransaction なら CommitRetaining をします（トランザクションを閉じないので、クエリーは開いたままです）。
- **ほかの DataSet**（ZeosLib など）では、何もしません。**OnAfterApply** で、その DataSet のやり方で送ります。
- goAutoApply を外すと、送るのはアプリの役目です（ほかの処理と、1 つのトランザクションにまとめたいときなど）。

### 1.6 書けなかったとき

データベースが値を受け付けない（型が合わない・一意の制約に反するなど）と、TCgDBLink は **OnApplyError** を呼びます。

- **AAction を geSkip にする**と、その行を飛ばして、残りを書きます。
- **何もしない**（geAbort のまま）と、残りを書いたあとで、例外 **ECgDBLink** になります。メッセージに、書けなかった値とわけが入ります。
- **すぐに書く形**では、書けなかった行を、**データベースの値に戻します**（新しい行なら、グリッドから消します）。グリッドとデータベースが、食い違ったままにならないためです。
- **まとめて書く形**では、書けなかった行は「変わったまま」残ります。直してから、もう一度 Apply します。

### 1.7 気をつけること

| こと | どうなるか・どうするか |
|---|---|
| アプリが Grid.Clear・LoadFromCsv をした | 行とデータベースの対応がなくなるので、TCgDBLink は**読み直すまで書きません**（Detached が True）。データベースの行を、まとめて消すことはしません。Load で、またつながります |
| ほかの人が、データベースを変えた | グリッドには出ません。Load（読み直す）で出ます |
| キーの列を直した | 読んだときのキーで探して、書き換えます（ただし、主キーを直す画面は、ふつう作りません。キーの列は ReadOnly に） |
| 並べ替え・絞り込みをした | そのまま直せます。行は、見える順ではなく、行ごとの番号で見分けます |
| KeyField を空にした | 1 つ目のフィールドを、キーにします |
| 大きな表 | Load は全部の行を読みます。2 万行・7 列で 62 ms（参考の値）。何十万行もある表は、SQL の where で絞って読みます |
| goAutoFitCols | 読んだあとに、列の幅を中身に合わせます。列の幅を自分で決めたいなら、Options から外します |

### 1.8 見本：demo\Lazarus\tcEditGridDB

商品の表（ID・コード・商品名・単価・在庫・入荷日・在庫あり）を、SQLite で直す見本です。`tcEditGridDB.lpi` を開いて実行します。

- 初めて起動したとき、アプリの隣に `goods.db` を作り、見本の 4 行を入れます。
- 部品は、コードで作っていますが、中身は 1.2 の表のとおり「プロパティを決める」だけです。データベースへ書く処理は、1 行も書いていません。
- 「追加」「削除」「読み直す」のボタンは、1.2 の 1 行を呼ぶだけです。
- `sqlite3.dll` がなければ、Windows に入っている `winsqlite3.dll` を使います（64 ビットのとき）。

---

## 2. リファレンス（TCgDBLink）

部品は `uCgDBLink`（パッケージ cxgrid）。Grid には、TCeditGrid のほか、TCgrid も結べます（TCgrid では、コードで直した行を書きます）。

### 2.1 プロパティ（オブジェクトインスペクタに出るもの）

| プロパティ | 型 | 既定 | 説明 |
|---|---|---|---|
| Active | Boolean | False | True にすると読む。設計時に True にしておけば、フォームを開いたときに読む |
| DataSet | TDataSet | | 読み書きする DataSet（TSQLQuery・TBufDataset など） |
| Grid | TCgrid | | 結ぶグリッド（TCeditGrid・TCgrid） |
| KeyField | string | 空 | 行を見分けるフィールド（主キー）。空なら 1 つ目のフィールド |
| Options | TCgDBLinkOptions | [goAutoApply, goAutoFitCols] | goAutoApply：TSQLQuery なら、書いたあと ApplyUpdates と CommitRetaining までする。goAutoFitCols：読んだあと、列の幅を中身に合わせる |
| WriteMode | TCgDBWriteMode | gwImmediate | gwImmediate：操作のたびに書く。gwOnApply：Apply で、まとめて書く |

### 2.2 プロパティ（コードから読むもの）

| プロパティ | 型 | 説明 |
|---|---|---|
| DeletedCount | Integer | いちばん新しい Apply で、消した行の数 |
| Detached | Boolean | グリッドを全部消された（Clear・CSV の読み込み）ので、読み直すまで書かない |
| InsertedCount | Integer | いちばん新しい Apply で、足した行の数 |
| SkippedCount | Integer | いちばん新しい Apply で、書けずに飛ばした行の数 |
| UpdatedCount | Integer | いちばん新しい Apply で、直した行の数 |

### 2.3 メソッド

| メソッド | 説明 |
|---|---|
| Apply: Integer | 変わった行・足した行・消した行を DataSet に書き、書いた行の数を返す。すぐに書く形でも呼べる（待っているぶんを、すぐに書く） |
| KeyOfRow(ADataRow): string | データ行のキー。データベースにまだない行は空 |
| Load | DataSet の全部の行を、グリッドに出す（前の行は消す）。DataSet が閉じていれば開く |
| Modified: Boolean | まだ書いていない変更があるか |
| RowOfKey(AKey): Integer | キーの値の行（データ行の番号）。なければ -1 |

### 2.4 イベント

| イベント | 呼ぶとき | 使い道 |
|---|---|---|
| OnAfterApply | DataSet に書いたあと（goAutoApply の送りのあと） | TSQLQuery 以外の DataSet で、データベースへ送る。状態の表示 |
| OnAfterLoad | 読んだあと | 件数の表示。読んだあとの列の調整 |
| OnApplyError | 行を書けなかったとき | AAction を geSkip にすると、飛ばして続ける。ADataRow はデータ行（消すときは -1） |

### 2.5 コードの例

**「保存」ボタンで、まとめて書く**（WriteMode を gwOnApply にしたとき）：

```pascal
procedure TForm1.SaveButtonClick(Sender: TObject);
var
  N: Integer;
begin
  N := Link.Apply;   // 書いた行の数
  StatusLabel.Caption := Format('%d 行を保存しました', [N]);
end;
```

**閉じる前に、保存していない変更を聞く**：

```pascal
procedure TForm1.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if Link.Modified then
    case MessageDlg('保存していない変更があります。保存しますか', mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
      mrYes: Link.Apply;
      mrCancel: CanClose := False;
    end;
end;
```

**書けなかった行を飛ばし、あとで知らせる**：

```pascal
procedure TForm1.LinkApplyError(Sender: TObject; ADataRow: Integer; E: Exception;
  var AAction: TCgDBErrorAction);
begin
  FErrors.Add(Format('%d 行目：%s', [ADataRow + 1, E.Message]));
  AAction := geSkip;
end;
```
