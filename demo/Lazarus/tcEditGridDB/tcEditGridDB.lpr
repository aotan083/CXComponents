program tcEditGridDB;
{ TCeditGrid をデータベースの入力画面にする見本（取説 CXGrids_Usage.md 4 章）。
  データベース：SQLite（このアプリの隣の goods.db。無ければ作り、見本の行を入れる）。
  つなぎ：SQLdb（TSQLite3Connection・TSQLTransaction・TSQLQuery）と TCgDBLink。

  ノーコードで作れること：下の CreateDemo の中身は、ほとんどが「プロパティを決める」だけで、
  フォームに部品を置いてオブジェクトインスペクタで決めるのと同じ。データベースへ書く処理は、1 行も書いていない
  （TCgDBLink の Active = True・Options の goAutoApply で、読む・書く・データベースへ送るまでする）。
  ボタンの処理は、組み込みの操作を 1 行で呼ぶだけ。

  操作：
  - 行をダブルクリック・Enter・F2 → その行を直す。Enter で確定（データベースへ書く）・Esc で取り消し
  - 「追加」 → 新しい行を入れる。確定すると、データベースが ID を付け、グリッドに出る
  - 行を選んで「削除」 → グリッドとデータベースから消す
  - 「読み直す」 → データベースから読み直す }
{$mode objfpc}{$H+}
{$codepage utf8}
uses
  Interfaces, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Dialogs, DB,
  sqldb, sqlite3conn, sqlite3dyn, uCedit, uCgrid, uCeditGrid, uCgDBLink;

type
  TGridDbDemo = class(TForm)
  public
    Grid: TCeditGrid;
    Conn: TSQLite3Connection;
    Trans: TSQLTransaction;
    Query: TSQLQuery;
    Link: TCgDBLink;
    constructor CreateDemo;
    procedure PrepareDb;
    procedure DoAdd(Sender: TObject);
    procedure DoDelete(Sender: TObject);
    procedure DoReload(Sender: TObject);
  end;

function AddButton(AOwner: TForm; AParent: TWinControl; AX: Integer; const ACaption: string; AEvent: TNotifyEvent): TButton;
begin
  Result := TButton.Create(AOwner);
  Result.Parent := AParent;
  Result.SetBounds(AX, 4, 100, 28);
  Result.Caption := ACaption;
  Result.TabStop := False;
  Result.OnClick := AEvent;
end;

function AddCol(AGrid: TCgrid; const ATitle, AField: string; ADataType: TCeDataType; AWidth: Integer): TCgridColumn;
begin
  Result := TCgridColumn(AGrid.Columns.Add);
  Result.Title.Caption := ATitle;
  Result.FieldName := AField;            // この列と、データベースのフィールドを結ぶ
  Result.DataType := ADataType;
  Result.Width := AWidth;
end;

constructor TGridDbDemo.CreateDemo;
var
  P: TPanel;
  Info: TLabel;
  C: TCgridColumn;
begin
  inherited CreateNew(nil);
  Caption := 'TCeditGrid：データベースの入力画面（SQLite・TCgDBLink）';
  SetBounds(0, 0, 900, 560);
  Position := poScreenCenter;
  P := TPanel.Create(Self);
  P.Parent := Self; P.Align := alTop; P.Height := 36; P.BevelOuter := bvNone;
  AddButton(Self, P, 6, '追加', @DoAdd);
  AddButton(Self, P, 110, '削除', @DoDelete);
  AddButton(Self, P, 214, '読み直す', @DoReload);
  Info := TLabel.Create(Self);
  Info.Parent := P; Info.SetBounds(324, 10, 560, 20);
  Info.Caption := 'ダブルクリック・Enter・F2 で直す → Enter で確定（データベースへ書く）・Esc で取り消し';

  { --- ここから下は、フォームに置いてオブジェクトインスペクタで決めるのと同じ（ノーコード） --- }
  Conn := TSQLite3Connection.Create(Self);
  Trans := TSQLTransaction.Create(Self);
  Conn.Transaction := Trans;
  Trans.DataBase := Conn;
  Conn.DatabaseName := ExtractFilePath(ParamStr(0)) + 'goods.db';
  Query := TSQLQuery.Create(Self);
  Query.DataBase := Conn;
  Query.Transaction := Trans;
  Query.SQL.Text := 'select id, code, name, price, qty, day, instock from goods order by id';

  Grid := TCeditGrid.Create(Self);
  Grid.Parent := Self;
  Grid.Align := alClient;
  Grid.ShowFilterRow := True;                     // 見出しの下の検索行で、絞り込める
  { 列（Columns）。FieldName でフィールドと結ぶ。データ型・桁・必須・入力の部品は、TCeditGrid の検査がそのまま効く }
  C := AddCol(Grid, 'ID', 'id', dtInteger, 50);         C.ReadOnly := True;   // データベースが付ける
  C := AddCol(Grid, 'コード', 'code', dtText, 70);      C.MaxLength := 10; C.CharKind := ckDigit; C.Required := True;
  C := AddCol(Grid, '商品名', 'name', dtText, 200);     C.MaxLength := 40; C.Required := True;
  C := AddCol(Grid, '単価', 'price', dtFloat, 90);      C.Format := '#,##0';
  C := AddCol(Grid, '在庫', 'qty', dtInteger, 70);
  C := AddCol(Grid, '入荷日', 'day', dtDate, 110);      C.InputKind := ikDate;
  C := AddCol(Grid, '在庫あり', 'instock', dtBoolean, 80); C.InputKind := ikCheck;

  Link := TCgDBLink.Create(Self);
  Link.DataSet := Query;
  Link.Grid := Grid;
  Link.KeyField := 'id';
  { Options の既定は [goAutoApply, goAutoFitCols]：書いたあと、ApplyUpdates と CommitRetaining までする }
  { --- ここまで --- }

  PrepareDb;
  Link.Active := True;                            // 読む（設計時に True にしておけば、フォームを開いたときに読む）
end;

{ 見本のデータベースを用意する（アプリのデータベースがあれば、要らない） }
procedure TGridDbDemo.PrepareDb;
var
  NewDb: Boolean;
begin
  {$IFDEF WINDOWS}
  { sqlite3.dll が無ければ、Windows に入っている winsqlite3.dll を使う（64 ビットだけ。呼び方が同じ） }
  {$IFDEF WIN64}
  if FileSearch('sqlite3.dll', ExtractFilePath(ParamStr(0)) + ';' + GetEnvironmentVariable('PATH')) = '' then
    SQLiteDefaultLibrary := 'winsqlite3.dll';
  {$ENDIF}
  {$ENDIF}
  NewDb := not FileExists(Conn.DatabaseName);
  Conn.Open;
  if NewDb then
  begin
    Conn.ExecuteDirect('create table goods (id integer primary key autoincrement, code varchar(10), name varchar(40), ' +
      'price double, qty integer, day date, instock boolean)');
    Conn.ExecuteDirect('insert into goods (code, name, price, qty, day, instock) values ' +
      '(''001'', ''りんご'', 120, 30, ''2026-12-01'', 1), (''002'', ''みかん'', 80, 50, ''2026-12-02'', 1), ' +
      '(''003'', ''ぶどう'', 450, 0, ''2026-12-03'', 0), (''004'', ''もも'', 300, 12, ''2026-12-04'', 1)');
    Trans.Commit;
  end;
end;

{ ボタンは、組み込みの操作を呼ぶだけ }
procedure TGridDbDemo.DoAdd(Sender: TObject);
begin
  Grid.SetFocus;
  Grid.BeginAdd;
end;

procedure TGridDbDemo.DoDelete(Sender: TObject);
begin
  if MessageDlg('選んだ行を消しますか', mtConfirmation, [mbYes, mbNo], 0) = mrYes then Grid.DeleteSelectedRows;
end;

procedure TGridDbDemo.DoReload(Sender: TObject);
begin
  Link.Load;
end;

var
  Demo: TGridDbDemo;
begin
  Application.Initialize;
  Demo := TGridDbDemo.CreateDemo;
  Application.ShowMainForm := False;
  Demo.Show;
  Application.Run;
  Demo.Free;
end.
