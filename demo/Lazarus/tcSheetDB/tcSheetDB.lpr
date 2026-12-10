program tcSheetDBDemo;
{ TCsheet をデータベースのフロントエンドにする見本（取説 11 章）。
  データベース：SQLite（このアプリの隣の goods.db。無ければ作り、見本の行を入れる）。
  つなぎ：SQLdb（TSQLite3Connection・TSQLTransaction・TSQLQuery）と TCsDBLink。
  Windows は sqlite3.dll（無ければ、64 ビットなら Windows に入っている winsqlite3.dll）、Linux は libsqlite3 を使う。

  操作：
  - セルを直す・下の空いた行に書く → 「保存」で、データベースに書いて確定する（ID は、データベースが付ける）
  - 行を選んで「行を消す」 → その行を、シートとデータベースから消す（「保存」で確定）
  - 「すぐに書く」に印 → セルを確定するたびに、データベースに書いて確定する
  - 「読み直す」 → データベースから読み直す（保存していない変更は捨てる） }
{$mode objfpc}{$H+}
{$codepage utf8}
uses
  Interfaces, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Dialogs, DB,
  sqldb, sqlite3conn, sqlite3dyn, uCsheet, uCsDBLink;

type
  TDbDemo = class(TForm)
  public
    Book: TCsheetBook;
    Conn: TSQLite3Connection;
    Trans: TSQLTransaction;
    Query: TSQLQuery;
    Link: TCsDBLink;
    Info: TLabel;
    Immediate: TCheckBox;
    constructor CreateDemo;
    procedure OpenDb;
    procedure Reload;
    procedure Save;
    procedure DoReload(Sender: TObject);
    procedure DoSave(Sender: TObject);
    procedure DoDelete(Sender: TObject);
    procedure DoImmediate(Sender: TObject);
    procedure LinkApplied(Sender: TObject);
    procedure ReloadLater(AData: PtrInt);
    procedure LinkError(Sender: TObject; ARow: Integer; E: Exception; var AAction: TCsDBErrorAction);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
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

constructor TDbDemo.CreateDemo;
var
  P: TPanel;
begin
  inherited CreateNew(nil);
  Caption := 'TCsheet：データベースのフロントエンド（SQLite・TCsDBLink）';
  SetBounds(0, 0, 1000, 640);
  Position := poScreenCenter;
  OnCloseQuery := @FormCloseQuery;
  P := TPanel.Create(Self);
  P.Parent := Self; P.Align := alTop; P.Height := 36; P.BevelOuter := bvNone;
  AddButton(Self, P, 6, '読み直す', @DoReload);
  AddButton(Self, P, 110, '保存', @DoSave);
  AddButton(Self, P, 214, '行を消す', @DoDelete);
  Immediate := TCheckBox.Create(Self);
  Immediate.Parent := P; Immediate.SetBounds(324, 8, 110, 24); Immediate.Caption := 'すぐに書く';
  Immediate.OnChange := @DoImmediate;
  Info := TLabel.Create(Self);
  Info.Parent := P; Info.SetBounds(444, 10, 540, 20);
  Book := TCsheetBook.Create(Self);
  Book.Parent := Self; Book.Align := alClient;
  Book.RenameSheet(0, '商品');

  Conn := TSQLite3Connection.Create(Self);
  Trans := TSQLTransaction.Create(Self);
  Conn.Transaction := Trans;
  Trans.DataBase := Conn;
  Query := TSQLQuery.Create(Self);
  Query.DataBase := Conn;
  Query.Transaction := Trans;
  Query.SQL.Text := 'select id, code, name, price, qty, day, instock from goods order by id';

  Link := TCsDBLink.Create(Self);
  Link.Sheet := Book.Sheets[0];
  Link.DataSet := Query;
  Link.KeyField := 'id';
  Link.OnAfterApply := @LinkApplied;
  Link.OnApplyError := @LinkError;
  OpenDb;
  Reload;
end;

procedure TDbDemo.OpenDb;
var
  Fn: string;
  NewDb: Boolean;
begin
  {$IFDEF WINDOWS}
  { sqlite3.dll が無ければ、Windows に入っている winsqlite3.dll を使う（64 ビットだけ。呼び方が同じ） }
  {$IFDEF WIN64}
  if (FileSearch('sqlite3.dll', ExtractFilePath(ParamStr(0)) + ';' + GetEnvironmentVariable('PATH')) = '') then
    SQLiteDefaultLibrary := 'winsqlite3.dll';
  {$ENDIF}
  {$ENDIF}
  Fn := ExtractFilePath(ParamStr(0)) + 'goods.db';
  NewDb := not FileExists(Fn);
  Conn.DatabaseName := Fn;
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

procedure TDbDemo.Reload;
begin
  Query.Close;
  Query.Open;
  Link.Load;
  Book.Sheets[0].AutoFitCol(1);
  Book.Sheets[0].AutoFitCol(2);
  Info.Caption := Format('%d 行を読みました', [Query.RecordCount]);
end;

{ シート → DataSet（Link.Apply）→ データベース（ApplyUpdates）→ 確定（Commit）。
  データベースが付けた ID を出すため、読み直す }
procedure TDbDemo.Save;
var
  U, I, D: Integer;
begin
  Link.Apply;
  U := Link.UpdatedCount; I := Link.InsertedCount; D := Link.DeletedCount;
  Reload;
  Info.Caption := Format('保存しました（直した %d・足した %d・消した %d）', [U, I, D]);
end;

procedure TDbDemo.LinkApplied(Sender: TObject);
begin
  Query.ApplyUpdates;
  Trans.CommitRetaining;
  if Link.WriteMode = dwImmediate then
  begin
    Info.Caption := Format('書きました（直した %d・足した %d）', [Link.UpdatedCount, Link.InsertedCount]);
    { 足した行の ID は、データベースが付ける（SQLdb は、Post の時点では分からない）。
      シートに ID を出すため、セルの確定が終わってから読み直す }
    if Link.InsertedCount > 0 then Application.QueueAsyncCall(@ReloadLater, 0);
  end;
end;

procedure TDbDemo.ReloadLater(AData: PtrInt);
begin
  Reload;
  Info.Caption := '足した行に ID を付けました';
end;

procedure TDbDemo.LinkError(Sender: TObject; ARow: Integer; E: Exception; var AAction: TCsDBErrorAction);
begin
  { 書けない行は飛ばして、知らせる（ほかの行は書く） }
  AAction := deSkip;
  ShowMessage(Format('%d 行目を書けませんでした：%s', [ARow + 1, E.Message]));
end;

procedure TDbDemo.DoReload(Sender: TObject);
begin
  if Link.Modified and (MessageDlg('保存していない変更を捨てて、読み直しますか', mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then Exit;
  Reload;
end;

procedure TDbDemo.DoSave(Sender: TObject);
begin
  Save;
end;

procedure TDbDemo.DoDelete(Sender: TObject);
var
  S: TCsheet;
  Sel: TCsRange;
begin
  S := Book.Sheets[0];
  Sel := S.Selection;
  if Sel.Row1 < 1 then Exit;
  if MessageDlg(Format('%d〜%d 行目を消しますか', [Sel.Row1 + 1, Sel.Row2 + 1]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  Link.DeleteRows(Sel.Row1, Sel.Row2);
  Query.ApplyUpdates;
  Trans.CommitRetaining;
  Info.Caption := Format('%d 行を消しました', [Link.DeletedCount]);
end;

procedure TDbDemo.DoImmediate(Sender: TObject);
begin
  if Immediate.Checked then
  begin
    if Link.Modified then Save;
    Link.WriteMode := dwImmediate;
  end
  else
    Link.WriteMode := dwOnApply;
end;

procedure TDbDemo.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if not Link.Modified then Exit;
  case MessageDlg('変更を保存しますか', mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
    mrYes: Save;
    mrCancel: CanClose := False;
  end;
end;


var
  Demo: TDbDemo;
begin
  Application.Initialize;
  Demo := TDbDemo.CreateDemo;
  Application.ShowMainForm := False;
  Demo.Show;
  Application.Run;
  Demo.Free;
end.
